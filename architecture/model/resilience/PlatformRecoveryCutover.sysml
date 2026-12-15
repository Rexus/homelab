package PlatformRecoveryCutover {
    private import Parts::Part;
    private import ScalarValues::Boolean;
    private import ScalarValues::String;

    item def AcceptedRecoveryPlan {
        attribute approvedPlanSha256 : String;
        attribute observedPlanSha256 : String;
        attribute retainedInputsMatch : Boolean;
        attribute exactPlanAccepted : Boolean = retainedInputsMatch and approvedPlanSha256 == observedPlanSha256;
        doc /* The recovery operator selects one plan and separately approved SHA-256. Check
            independent Git commit bundles, private retained input hashes, artifact and
            manifest locks and the selected VM and cluster inventory before execution. */
    }

    item def NativeRecoveryJobReadback {
        attribute journaledClusterIdentity : String;
        attribute observedClusterIdentity : String;
        attribute journaledUid : String;
        attribute observedUid : String;
        attribute actualJobObserved : Boolean;
        attribute journalMatchesPlanAndJobSpec : Boolean;
        attribute observedJobMatchesPlanAndJobSpec : Boolean;
        attribute terminalSuccessObserved : Boolean;
        attribute nativeJobAccepted : Boolean = actualJobObserved and
            journalMatchesPlanAndJobSpec and observedJobMatchesPlanAndJobSpec and
            journaledClusterIdentity == observedClusterIdentity and
            journaledUid == observedUid and terminalSuccessObserved;
        doc /* The first bind requires accepted planned intent and a matching native Job.
            The private record is keyed by owning cluster, namespace and Job name. Journal
            and live annotations bind the recovery ID, exact plan SHA-256 and desired spec
            SHA-256. Check the observed body against the desired spec with API defaults
            allowed. Re-observe the same UID and succeeded count of one. A missing, failed,
            replaced or mutated UID-bound Job cannot authorize destructive replay. */
    }

    item def ProductVerificationReadback :> NativeRecoveryJobReadback {
        attribute expectedContentObserved : Boolean;
        attribute deniedAccessObserved : Boolean;
        attribute productVerified : Boolean = nativeJobAccepted and expectedContentObserved and deniedAccessObserved;
        doc /* Independently check accepted content and a negative authorization request.
            The in-cluster product verification Job records scoped evidence separately
            from a native restore Job, when used by that product's restore path. */
    }

    item def RecoveryFences {
        attribute selectedFluxRootsPaused : Boolean;
        attribute selectedProductWritersFenced : Boolean;
        attribute applicableNativeHaReleased : Boolean;
        attribute selectedNicsIsolated : Boolean;
        attribute isolatedRestorePermitted : Boolean = selectedFluxRootsPaused and
            selectedProductWritersFenced and applicableNativeHaReleased and selectedNicsIsolated;
        doc /* Each selected native restore acts under its applicable fences, established at
            the owning boundary. Prepare HA and NIC fencing before guest start; establish
            Flux and selected product-writer fences where native cluster work requires them. */
    }

    item def RecoveryCutoverGate {
        attribute explicitResumeForExactPlan : Boolean;
        attribute selectedProductsVerifiedByOwningCluster : Boolean;
        attribute normalSourceOwnerAndRevisionRestored : Boolean;
        attribute exactScopedFluxReceiptsAccepted : Boolean;
        attribute productSpecificExecutionFencesQualified : Boolean;
        attribute scopedResumePermitted : Boolean = explicitResumeForExactPlan and
            selectedProductsVerifiedByOwningCluster and normalSourceOwnerAndRevisionRestored and
            exactScopedFluxReceiptsAccepted and productSpecificExecutionFencesQualified;
        attribute approvedAuthorityActiveWhereSelected : Boolean;
        attribute normalSourceAndOperatingHealthObserved : Boolean;
        attribute contentAndDenialReobservedAfterResume : Boolean;
        attribute exactSelectedProductionNicsAccepted : Boolean;
        attribute productionNetworkPermitted : Boolean = scopedResumePermitted and
            approvedAuthorityActiveWhereSelected and normalSourceAndOperatingHealthObserved and
            contentAndDenialReobservedAfterResume and exactSelectedProductionNicsAccepted;
        doc /* Apply independently to each selected cluster and require every selected product
            and operating gate before touching production NICs. Flux must read the same Job
            UID with Complete=True and no active Pods or Failed=True condition. Optional
            product-specific conditions include Orca's terminal execution cancellation and
            ticket rotation. Network data and credentials stay with their approved owners. */
    }

    item def ScopedRestore;
    item def ApprovedWriterScope;
    item def OperatingReadback {
        attribute normalSourceAndOperatingHealthObserved : Boolean;
        doc /* Native Git source at the retained revision, scoped Flux canary and
            observed running consumers under the accepted operating payload. */
    }
    item def FenceRelease;
    item def NetworkAcceptance;
    item def RecoveryCutoverReceipt {
        attribute acceptedPlanSha256 : String;
        attribute verifiedNativeJobUid[1..*] : String;
        attribute primaryPackageSourceCommit[1..*] : String;
        doc /* The final resumed receipt persists the plan digest, actual per-product
            verification Job identities and the primary package's source commits. Other
            tier source details remain in their accepted package and native scope evidence.
            The earlier verified-isolated receipt does not authorize cutover. */
    }

    port def PlanOut { out item plan : AcceptedRecoveryPlan; }
    port def PlanIn { in item plan : AcceptedRecoveryPlan; }
    port def FenceOut { out item permit[0..1] : FenceRelease; }
    port def FenceIn { in item permit[0..1] : FenceRelease; }
    port def RestoreOut { out item request[0..1] : ScopedRestore; }
    port def RestoreIn { in item request[0..1] : ScopedRestore; }
    port def VerifyOut { out item observation : ProductVerificationReadback; }
    port def VerifyIn { in item observation : ProductVerificationReadback; }
    port def WriterOut { out item scope[0..1] : ApprovedWriterScope; }
    port def WriterIn { in item scope[0..1] : ApprovedWriterScope; }
    port def OperatingOut { out item observation : OperatingReadback; }
    port def OperatingIn { in item observation : OperatingReadback; }
    port def NetworkOut { out item acceptance[0..1] : NetworkAcceptance; }
    port def NetworkIn { in item acceptance[0..1] : NetworkAcceptance; }

    part <'HL-REC-CUTOVER'> 'Accepted platform recovery and cutover' {
        doc /* Existing Tier 1 recovery tooling runs from an independent Linux host. The
            reference scope is Tier 1 or the explicit Tier 0 plus Tier 1 all-vms profile.
            An approved plan selects the actual hosts, guests, storage and NICs on surviving
            or prepared Proxmox. Complete host loss has a separate manual foundation sequence.
            Automated Tier 2 workload recovery and site qualification remain open. */

        part <'HL-REC-CUTOVER-CUSTODY'> 'Plan approval and retained inputs' {
            ref part retainedCopy : HomelabCapabilityArchitecture::BackupRecovery =
                RecoveryAccessArchitecture::'Authorized recovery path'.'Independent retained copy';
            ref part custody : HomelabLogicalArchitecture::RecoveryCustody =
                RecoveryAccessArchitecture::'Authorized recovery path'.'Offline custody';
            port plan : PlanOut;
            doc /* The authorized operator approves the digest and scoped recovery selections.
                Independent storage supplies pinned packages and backups. Required authorized
                custody access leaves the root signing key offline. */
        }
        part <'HL-REC-CUTOVER-RUNNER'> 'Independent recovery runner' {
            port plan : PlanIn;
            port fences : FenceIn;
            port restore : RestoreOut;
            item admission : AcceptedRecoveryPlan;
            bind admission = plan.plan;
            assert constraint {
                SequenceFunctions::size(restore.request) == 0 or
                (admission.exactPlanAccepted and SequenceFunctions::size(fences.permit) == 1)
            }
            doc /* Lock the isolated workspace to the exact plan. Stage retained automation,
                artifact and custody inputs on independent Linux. Write verified-isolated
                evidence by default. A resumed-plan retry with a matching final receipt
                re-observes live identity and content under verify mode without rebuilding. */
        }
        part <'HL-REC-CUTOVER-FENCES'> 'Independent recovery fences' {
            item conditions : RecoveryFences;
            port ready : FenceOut;
            part <'HL-REC-CUTOVER-FLUX-FENCE'> 'Flux root suspension';
            part <'HL-REC-CUTOVER-WRITER-FENCE'> 'Product writer and trigger isolation';
            part <'HL-REC-CUTOVER-HA-FENCE'> 'Selected Proxmox HA release';
            part <'HL-REC-CUTOVER-NIC-FENCE'> 'Selected Proxmox NIC isolation';
            assert constraint {
                SequenceFunctions::size(ready.permit) == 0 or conditions.isolatedRestorePermitted
            }
            doc /* Pause accepted roots, retain native writer states, and stop selected
                writer pods or CronJobs. Save original HA intent and observe release of
                selected registered VMIDs. Restore with an isolated recovery bridge. */
        }
        ref part <'HL-REC-CUTOVER-TARGET'> 'Isolated restore target' : Part =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Isolated restore target' {
            port recovery : RestoreIn;
            port products : VerifyOut;
            part <'HL-REC-CUTOVER-JOB'> 'UID-bound product verification Job' {
                item observed : ProductVerificationReadback;
            }
            bind products.observation = 'UID-bound product verification Job'.observed;
            doc /* Run the selected native restore under its product contract. Re-observe
                accepted content and denied access. Bind the verification result to the
                native Job UID in its owning cluster and exact plan. */
        }
        part <'HL-REC-CUTOVER-ACCEPT'> 'Recovery and operating gates' {
            port verifiedProduct : VerifyIn;
            port writer : WriterOut;
            port operating : OperatingIn;
            port approvedNics : NetworkOut;
            item gate : RecoveryCutoverGate;
            bind gate.normalSourceAndOperatingHealthObserved = operating.observation.normalSourceAndOperatingHealthObserved;
            assert constraint {
                SequenceFunctions::size(writer.scope) == 0 or
                (verifiedProduct.observation.productVerified and gate.scopedResumePermitted)
            }
            assert constraint {
                SequenceFunctions::size(approvedNics.acceptance) == 0 or gate.productionNetworkPermitted
            }
            doc /* Verify normal Git ownership at the retained revision before resumption.
                Bind resumption to this cluster's suspended native Flux resource UIDs and
                its actual product verification Job UIDs. Require operating checks and
                repeated content and denied-access evidence before NIC changes. */
        }
        ref part <'HL-REC-CUTOVER-WRITER'> 'Approved tier writer' : Part =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Approved tier writer' {
            port resumed : WriterIn;
            port observed : OperatingOut;
            doc /* The original owning cluster resumes its authorized Flux roots from the
                approved source. The operator verifies its revision, canary and running
                consumers. GitLab CI triggers, schedules and runner managers need separate
                acceptance. Resumption of Flux roots does not authorize these writers. */
        }
        part <'HL-REC-CUTOVER-NETWORK'> 'Gated production NICs' {
            port accepted : NetworkIn;
            item <'HL-REC-CUTOVER-COMPLETED'> 'Final acceptance receipt'[0..1] : RecoveryCutoverReceipt;
            attribute selectedNicAndHaCommandsSucceeded : Boolean;
            assert constraint {
                SequenceFunctions::size('Final acceptance receipt') == 0 or
                (SequenceFunctions::size(accepted.acceptance) == 1 and selectedNicAndHaCommandsSucceeded)
            }
            doc /* Apply only approved VMIDs and their full accepted NIC configurations.
                Then restore saved native HA supervision and retain the plan, native
                verification Job identities and primary source commits in the final receipt.
                Command completion is separate from site network and HA qualification. */
        }

        flow <'HL-REC-CUTOVER-PLAN'> 'Plan and provenance'
            from 'Plan approval and retained inputs'.plan.plan to 'Independent recovery runner'.plan.plan;
        flow <'HL-REC-CUTOVER-FENCE'> 'Isolation confirmed'
            from 'Independent recovery fences'.ready.permit to 'Independent recovery runner'.fences.permit;
        flow <'HL-REC-CUTOVER-RESTORE'> 'Scoped native restore'
            from 'Independent recovery runner'.restore.request to 'Isolated restore target'.recovery.request;
        flow <'HL-REC-CUTOVER-VERIFIED'> 'Verified native Job UID'
            from 'Isolated restore target'.products.observation to 'Recovery and operating gates'.verifiedProduct.observation;
        flow <'HL-REC-CUTOVER-RESUME'> 'Resume approved scope'
            from 'Recovery and operating gates'.writer.scope to 'Approved tier writer'.resumed.scope;
        flow <'HL-REC-CUTOVER-OPERATING'> 'Operating health and source'
            from 'Approved tier writer'.observed.observation to 'Recovery and operating gates'.operating.observation;
        flow <'HL-REC-CUTOVER-RECONNECT'> 'Exact NICs only'
            from 'Recovery and operating gates'.approvedNics.acceptance to 'Gated production NICs'.accepted.acceptance;
    }

    dependency <'HL-REC-CUTOVER-RECOVER-STATE'> 'Implements scoped native recovery'
        from 'Accepted platform recovery and cutover' to HomelabChangeFunctionalArchitecture::recoverChangeState;
    dependency <'HL-REC-CUTOVER-APPROVED-WRITER'> 'Resumes the existing approved writer'
        from 'Accepted platform recovery and cutover'::'Approved tier writer' to HomelabChangeFunctionalArchitecture::resumeApprovedWriter;
    dependency <'HL-REC-CUTOVER-PROXMOX'> 'Uses selected Proxmox network and HA controls'
        from 'Accepted platform recovery and cutover'::'Gated production NICs' to PlatformProductArchitecture::ProxmoxVirtualization;
    dependency <'HL-REC-CUTOVER-SERVICES'> 'Tier 1 recovery scope'
        from 'Accepted platform recovery and cutover'::'Isolated restore target' to HomelabLogicalArchitecture::context::homelab::'Services KaaS';
    dependency <'HL-REC-CUTOVER-CONTROL'> 'Optional Tier 0 scope in the all-vms profile'
        from 'Accepted platform recovery and cutover'::'Isolated restore target' to HomelabLogicalArchitecture::context::homelab::'Control KaaS';

    verification def <'HL-VC-PLATFORM-RECOVERY-CUTOVER'> assessPlatformRecoveryCutover {
        subject cutover = 'Accepted platform recovery and cutover';
        objective { doc /* Verify restore and production reconnect only within an explicitly
            accepted scope and with current native evidence. */ }
        doc Method /* Planned site qualification. Refuse altered plan and inputs, mismatched
            cluster or changed NIC membership, failed, missing or replaced native Jobs, and
            unmatched retained Flux suspension UIDs. Verify repeat observation of matching
            Jobs, one approved writer, normal source ownership, content and access refusal.
            Interrupt before and after the final receipt. Observe that restore-only and
            refusals before NIC commands leave NICs isolated. Check all NICs and HA after a
            partial cutover or command error. Keep Tier 0 foundation
            survival, product restoration and Tier 2 workload recovery separately qualified. */
    }
    dependency <'HL-REC-CUTOVER-VERIFY-CHANGE'> from assessPlatformRecoveryCutover to HomelabChangeVerification::assessChangeStateCustody;
    dependency <'HL-REC-CUTOVER-VERIFY-INPUTS'> from assessPlatformRecoveryCutover to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
    dependency <'HL-REC-CUTOVER-VERIFY-TIER0'> from assessPlatformRecoveryCutover to HomelabRecoveryVerificationCases::assessTier0Recovery;
    dependency <'HL-REC-CUTOVER-VERIFY-TIER1'> from assessPlatformRecoveryCutover to HomelabRecoveryVerificationCases::assessTier1Recovery;
}
