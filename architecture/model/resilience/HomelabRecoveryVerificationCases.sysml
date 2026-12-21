package HomelabRecoveryVerificationCases {
    verification def <'HL-VC-FAILURE-RESTORATION'> assessFailureRestoration {
        subject system : HomelabLogicalArchitecture::Homelab;
        in item plans[1..*] : HomelabRecoveryRequirements::FailureRestorationPlan;
        objective { verify HomelabRecoveryRequirements::failureRestoration; }
        doc Setup /* Reconcile each failure scenario and affected service to a named owner,
            approved plan, SLA revision, clock origin, deadlines, dependencies and probes.
            Include faults where failover keeps the service available. Reject uncovered rows. */
        doc Action /* In an authorized exercise or incident record the agreed start event,
            first confirmed service return and requalification of the selected protection.
            Run AssessRestoration per service and failure using the applicable plan and
            the same incident origin for both observations. Preserve the first confirmed
            times and any previous misses in the incident record. Escalate to the owner. */
        doc Method /* Exercise equality at each deadline, late completion and an outstanding
            milestone positively observed past its limit. Repeat with missing evidence,
            a different start event, an unapproved plan and an unknown target. Refuse
            a future time or evidence for another service, probe or SLA revision. Pair a
            proven miss with an unresolved result, then recheck after successful repair. */
        doc Acceptance /* Apply MeetsRestorationSla per row. Continuous operation requires
            evidence of continuity for zero service interruption. Only two met milestones
            and a passing joint check qualify. An unproven milestone remains open even
            after its deadline. A confirmed miss prevails over an open result and remains
            a miss after later recovery. Assess current service and protection separately. */
    }
    dependency <'HL-VC-RESTORATION-CLOCK'> from assessFailureRestoration to HomelabRecoveryRequirements::MeetsRestorationSla;
    dependency <'HL-VC-RESTORATION-ROW'> 'Evaluate each affected service'
        from assessFailureRestoration to HomelabRecoveryRequirements::AssessRestoration;
    verification def <'HL-VC-VM-LOSS'> assessVmLoss {
        subject service : HomelabRecoveryRequirements::VmBackedService;
        objective { verify HomelabRecoveryRequirements::vmLoss; }
        doc /* Identify each commissioned service and its target. Under separate authority
            lose each member once from a healthy selection, including any active writer.
            Check actual client paths and protected state on the remaining VMs before
            repair. Apply the restoration case for the two SLA milestones. Record recovery
            only for a standalone service. Do not count it as a pass for VM redundancy. */
    }
    dependency <'HL-VC-VM-LOSS-RESTORE'> from assessVmLoss to assessFailureRestoration;
    verification def <'HL-VC-HOST-HA'> assessHostDegradation {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective {
            verify HomelabRecoveryRequirements::hostHighAvailability;
            verify HomelabRecoveryRequirements::redundantService;
        }
        doc /* For each authorized single host loss from healthy placement, check residual
            hosts, voters, fenced writer, storage, admitted operations and acknowledged
            state separately. At two hosts withdraw HA. Re-evaluate the residual margin
            without injecting a second loss. Repair, rejoin and catch up before rechecking
            the selected protection and both SLA deadlines. Assess VM loss separately. */
    }
    dependency <'HL-VC-HOST-PLAN'> from assessHostDegradation to assessFailureRestoration;
    verification def <'HL-VC-HOST-MAINTENANCE'> assessHostMaintenance {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::hostMaintenance; }
        doc Population /* Evaluate HostMaintenancePopulation for three (reject), four,
            five, ten and one hundred independent hosts (pass the population check).
            Verify that three still meets HighAvailabilityPopulation. */
        doc Method /* For each candidate in a healthy selection, project all moves
            together. Check the drained placement and remove each remaining host in
            turn analytically. Check configured cluster, storage and service quorums
            independently, fencing, durable writes, replica placement, network and
            capacity for all concurrent recoveries. Preserve each selected loss budget. */
        doc Refusal /* Four equal voters requiring three votes retain quorum after a
            drain but lose it on a further voter loss. Refuse that HA claim. Also refuse
            a blocked guest move, shared capacity shortfall, disabled HA, stale evidence,
            a second simultaneous drain or incomplete requalification. */
        doc Interruption /* For each drained target, consider each distinct failed host.
            At four, verify the sequence 4 → 3 → 2 → 3 → 4. At two, suspend the work,
            withdraw HA and verify survivor safety and service independently. Keep the
            target excluded. Check authority, restore the failed host first and verify
            identity, state catch-up, quorum, placement, capacity and service on the
            original drained set. Require fresh authorization to resume this window.
            Reject a substituted host, stale evidence, unavailable quorum, incomplete
            service recovery or reuse of the initial approval. Escalate unsafe repair.
            Repeat at five with 5 → 4 → 3 → 4 → 5. Three cannot release this hold. */
        doc Acceptance /* Compare the proposed and observed evacuation in a separately
            authorized window. Confirm the full selection after the maintenance target
            returns before considering another drain. Verify the service and protection
            milestones separately for each affected service from its original SLA event,
            retaining misses across retries. A planned drain supplies no failure
            observation. Leave missing site evidence open. */
    }
    dependency <'HL-VC-HOST-MAINTENANCE-PATH'> from assessHostMaintenance
        to PlatformFunctionalArchitecture::maintainHostCapacity;
    dependency <'HL-VC-HOST-MAINTENANCE-GROUPS'> from assessHostMaintenance
        to PlatformVerificationCases::assessProtectedVmGroup;
    dependency <'HL-VC-HOST-MAINTENANCE-MOVE'> 'For live moves' from assessHostMaintenance
        to PlatformAvailabilityScenarios::assessPlannedLiveMigration;
    dependency <'HL-VC-HOST-MAINTENANCE-LOSS'> from assessHostMaintenance to assessHostDegradation;
    dependency <'HL-VC-HOST-MAINTENANCE-SLA'> from assessHostMaintenance to assessFailureRestoration;
    case <'HL-VAL-HOST-MAINTENANCE'> validateHostMaintenance {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can both roles decide when planned maintenance preserves the
                services they depend on and when to stop or postpone it? */
        }
        doc Scenario /* Compare a qualified window, a three-host refusal and a larger
            pool with a blocked move. Ask the participants to identify usable services,
            identify which host to restore after a loss and explain when to escalate.
            Ask separately when they would resume this window and when they would
            permit a different host to drain. */
        doc Decision /* Record each role's judgment, reasons and unresolved needs
            separately from verification results. A walkthrough leaves site acceptance open. */
    }
    dependency <'HL-VAL-HOST-MAINTENANCE-SCENARIO'> from validateHostMaintenance
        to HomelabSystemSpecification::maintainHost;
    dependency <'HL-VAL-HOST-MAINTENANCE-EVIDENCE'> from validateHostMaintenance to assessHostMaintenance;
    verification def <'HL-VC-CONFIGURATION'> assessConfigurationResilience {
        subject configuration : PlatformConfiguration::PlatformConfiguration;
        objective {
            doc /* Analytical screening of the reusable configuration contracts. This does
                not verify a runtime service or close the host-loss/write-durability cases. */
        }
        doc Method /* Native model validation, collection/binding inspection and evaluation
            of the owning native quorum, replica-placement and OSD-count predicates. */
        doc Setup /* Record all model and evaluator revisions and the actual input vectors.
            Include the selected ThreeHostBaseline, a materially different eligible topology,
            and ineligible boundaries. Unselected baseline worker/OSD counts remain unknown;
            illustrative inputs do not become selected inventory. */
        doc Action /* Check that configured counts constrain native host/member/OSD collections
            and that selected baseline subsets close the intended collections. Evaluate valid
            and invalid voter distributions, replica host separation, I/O floors and positive
            heterogeneous OSD populations. Exercise loss of every represented host analytically.
            Retain expected and observed outcomes; fail on unavailable/non-Boolean evaluation. */
        doc Acceptance /* Eligible inputs satisfy the stated native predicates; ineligible
            host/quorum/replica/OSD inputs fail them. No constraint is relaxed to fit a fixture
            or renderer. Unknown mandatory inputs leave that configuration incomplete. This
            screen does not prove capacity, actual CRUSH placement, durable media, fencing,
            workload recovery or zero loss of acknowledged writes. */
    }
    dependency <'HL-VC-CONFIGURATION-BASELINE'> 'Selected configuration under assessment'
        from assessConfigurationResilience to ThreeHostBaseline::configuration;
    verification def <'HL-VC-CONTROL-WRITES'> assessControlHostLossWrites {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::controlWriteDurability; }
        doc Method /* Authorized fault-injection demonstration and storage/fencing inspection;
            planned, not executed. No disruptive action is authorized by this case definition. */
        doc Setup /* Use HomelabControlWriteCoverage to identify the reference owners and success
            boundaries. Enumerate every commissioned Control dataset, including additional
            site-selected services. Qualify healthy placement, durable flushes, writer/quorum settings,
            independent inputs and surviving capacity. Record unique operations and actual success
            acknowledgments in an independent observer outside the host being failed.
            Inspect the runtime and backing references for Control API, directory and issuer
            state. Resolve actual placement and any variant or backing changes before testing. */
        doc Action /* In separate trials starting healthy, fail each configured host (A, B and C
            for ThreeHostBaseline), including database
            primary and Vault leader loss. Compare the acknowledged operation set after safe
            failover, continue acknowledged writes with the surviving hosts until the repair point,
            then repair/rejoin and compare again. Record interruption and uncertain/time-out
            outcomes separately. Inspect refusal of unsafe acknowledgments and stale promotion. */
        doc Acceptance /* Every successfully acknowledged persistent write remains represented
            by its committed record or valid subsequent service history, with zero omissions
            caused by host loss or failover; no competing writer or unsafe success is observed.
            Unacknowledged/uncertain operations are reconciled separately, not silently counted
            as lost acknowledged writes. PostgreSQL/Vault-only trials cannot pass the full
            Control obligation while other commissioned datasets remain uncovered. A documented
            bounded-loss profile, missing dataset boundary or missing observation cannot pass. */
    }
    dependency <'HL-VC-CONTROL-WRITES-SCOPES'> 'Dataset owners and acknowledgment boundaries'
        from assessControlHostLossWrites to HomelabControlWriteCoverage;
    dependency <'HL-VC-CONTROL-WRITES-CLUSTER-SCOPE'> 'Control KaaS API state readback scope'
        from assessControlHostLossWrites to HomelabControlWriteCoverage::'Control KaaS API state';
    dependency <'HL-VC-CONTROL-WRITES-DIRECTORY-SCOPE'> 'FreeIPA directory and DNS readback scope'
        from assessControlHostLossWrites to HomelabControlWriteCoverage::'FreeIPA directory and DNS';
    dependency <'HL-VC-CONTROL-WRITES-ISSUER-SCOPE'> 'OpenXPKI issuer state readback scope'
        from assessControlHostLossWrites to HomelabControlWriteCoverage::'OpenXPKI issuer state';
    dependency <'HL-VC-CONTROL-WRITES-NETBOX-SCOPE'> 'Covers relational and commissioned media writes'
        from assessControlHostLossWrites to assessNetBoxAcknowledgedWrites;
    dependency <'HL-VC-CONTROL-WRITES-INFRASTRUCTURE-SCOPE'> 'Covers acknowledged infrastructure state'
        from assessControlHostLossWrites to assessControlInfrastructureWrites;

    verification def <'HL-VC-CONTROL-NETBOX-MUTATIONS'> assessNetBoxAcknowledgedWrites {
        subject inventory : HomelabCapabilityArchitecture::InventoryManagement =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Inventory;
        objective { doc /* Qualify the actual relational and commissioned media success boundaries. */ }
        doc Method /* Planned. Record the effective CNPG and separate live RWX claim and their
            actual backing. Observe exact client-visible success for persistent database-only
            and admitted media mutations, including a file write, and for any supported change
            affecting both. Under the main host-loss case, independently compare the database
            history and original media bytes after losing each host, during degraded writes and
            after repair. Record the backing and flush observations before accepting success. */
        doc Acceptance /* Record both authoritative outcomes for a successful change that
            touches both. A timeout or partial outcome requires reconciliation through the
            original operation. File-backup endpoints and an isolated paired restore concern
            a different recovery boundary. Keep unqualified media durability and cross-store
            coordination open. This design declares no atomic combined write protocol. */
    }
    dependency <'HL-VC-CONTROL-NETBOX-WRITE-READBACK'> 'Uses the actual database and live media role'
        from assessNetBoxAcknowledgedWrites to HomelabControlWriteCoverage::'NetBox inventory state';
    dependency <'HL-VC-CONTROL-NETBOX-CNPG'> 'Reuses live database class qualification'
        from assessNetBoxAcknowledgedWrites to ControlServicesProductArchitecture::assessCnpgClaimStorage;

    verification def <'HL-VC-CONTROL-INFRASTRUCTURE-WRITES'> assessControlInfrastructureWrites {
        subject control : PlatformLogicalArchitecture::InfrastructureControl =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
        objective { doc /* Qualify preservation of an acknowledged Tier 0 infrastructure change. */ }
        doc Method /* Planned. Record the actual authority, original setup and backend lineage,
            durable accepted revision/resource bindings, and the filesystem or backend's device
            and host failure domains. Observe the actual returned success separately from
            approval, a saved plan, an applied-context marker and backend locking. Under the
            main host-loss case, reconcile surviving resources and original state before
            resuming with the recorded scoped writer. Distinguish an uncertain partial apply. */
        doc Acceptance /* After each one-host loss and subsequent degraded operation, compare
            the acknowledged bindings and revision history to the surviving originals. Verify
            that stale execution remains fenced. Qualify effective state persistence before
            accepting success. Local backend paths alone cannot establish this result. */
    }
    dependency <'HL-VC-CONTROL-INFRASTRUCTURE-READBACK'> 'Requires original state and acknowledged outcome evidence'
        from assessControlInfrastructureWrites to HomelabControlWriteCoverage::'Control infrastructure state';
    dependency <'HL-VC-CONTROL-INFRASTRUCTURE-STATE-CUSTODY'> 'Reuses original-state custody criteria'
        from assessControlInfrastructureWrites to HomelabChangeVerification::assessChangeStateCustody;
    dependency <'HL-VC-CONTROL-INFRASTRUCTURE-APPROVED-WRITER'> 'Reuses approved writer recovery criteria'
        from assessControlInfrastructureWrites to HomelabChangeVerification::assessAcceptedChangeRecovery;

    verification def <'HL-VC-CONTROL-AUDIT-RECEIPT'> assessAuditRequiredControlWrites {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::controlAuditReceipt; }
        doc Method /* Planned correlated write, receipt and fault observations in a separately
            authorized isolated environment. No implementation or result is assumed. */
        doc ModelProbe /* tests/fixtures/ControlAuditReceiptProbe.sysml exercises the consumer
            predicate on one matching synthetic receipt and independent absence, authority,
            durability and correlation negatives. tests/fixtures/IndependentReceiptProbe.sysml
            checks the selected voter layout and synthetic eligibility, replay, readback
            and response conditions. Actual evidence at the commit, receipt and response
            boundaries remains in this case's planned assessment. */
        doc Setup /* Enumerate commissioned audit-required operations and actual success interfaces.
            Identify the durable state/outcome and pending-evidence boundaries, operation and
            event identities, independent receipt authority and qualified host failure domains.
            Record state commits, protected originals, receipts and client-visible results with
            an observer that survives the subject host failure. Compare the configured syslog-ng
            receiver, local originals/queue and asynchronous checkpoint path separately. If no
            qualified end-to-end receipt is implemented, record the missing realization. */
        doc Action /* In separate trials from healthy, fail each host around the state commit,
            receipt commit and response boundaries. Exercise lost replies, recovery of a committed
            outcome awaiting audit, retry with the same operation and event, conflicting identities
            and invalid, missing, intent-only or mismatched receipts. Remove required durability
            or receipt availability to observe the pending/backpressure path. Include any direct
            write interface that could bypass the gate. Resume on the survivors, issue new writes
            and inspect the history again after repair and rejoin.
            Exercise logging startup and receipt validation with the monitored Control cluster,
            IdP or secrets service unavailable. */
        doc Acceptance /* Every observed service success follows both a durable terminal outcome
            and verification of its matching independent protected receipt. The outcome and
            original survive each one-host loss and subsequent degraded writes. Pending or
            uncertain results stay recoverable. Retry reconciles the original outcome and
            receipt without another mutation. Wrong authority, correlation, content or loss
            of required durability yields no unsafe success. Record interruption separately;
            scope, duration and runtime acceptance remain open without commissioning evidence. */
    }
    dependency <'HL-VC-CONTROL-WRITES-AUDIT-RECEIPT'> 'Host-loss assessment includes the audit gate'
        from assessControlHostLossWrites to assessAuditRequiredControlWrites;
    dependency <'HL-VC-AUDIT-RECEIPT-GATE'> 'Assesses the correlated success predicate'
        from assessAuditRequiredControlWrites to HomelabRecoveryRequirements::AuditRequiredControlSuccess;
    dependency <'HL-VC-AUDIT-RECEIPT-RECOVERY'> from assessAuditRequiredControlWrites
        to ProtectedLoggingVerificationCases::assessReceiptRecovery;
    dependency <'HL-VC-AUDIT-RECEIPT-INTAKE'> 'Assesses independent receipt issuance'
        from assessAuditRequiredControlWrites to HomelabTrustAndEvidenceContracts::acceptEvidence;
    dependency <'HL-VC-AUDIT-RECEIPT-OBSERVED-LOGGING'> 'Compares the bounded-loss reference logging path'
        from assessAuditRequiredControlWrites to HomelabControlWriteCoverage::'Protected evidence originals';
    verification def <'HL-VC-KAAS-HOST-LOSS'> assessKaasHostLoss {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::kaasHostLoss; }
        doc Method /* Authorized configured-host fault matrix and placement inspection; not executed. */
        doc Setup /* Establish each cluster's independent API/etcd/admin authority and agreed
            functional probes. Verify the selected voter/host distribution, endpoint redundancy
            and sufficient resources after any one host loss. Agree numeric timing criteria. */
        doc Action /* Fail each host separately from healthy state. Exercise Lab, Services and
            Control APIs/control operations through the surviving quorum; retain the selected
            configuration and operate degraded until repair. Restore and verify member rejoin. */
        doc Acceptance /* All three clusters meet their agreed control/API probes with their
            available members until repair and rejoin without creating a shared authority.
            Report measured interruption; timing acceptance remains pending until the owner
            fixes the numeric bound. No application-wide HA verdict follows from this case. */
    }
    verification def <'HL-VC-CONTROL-LAB-LOSS'> assessControlLabLoss {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::controlLabIndependence; }
        doc Method /* Authorized isolation demonstration; planned, not executed. */
        doc Setup /* Enumerate commissioned Control services, operating/recovery probes and
            independent inputs. Retain the shared Proxmox/storage/network providers. */
        doc Action /* Isolate Lab KaaS and its hosted services, exercise Control operations and
            the selected independent recovery paths, and record actual dependency retrievals. */
        doc Acceptance /* Every scoped Control service meets its probes without Lab execution,
            state, retrieval or startup credentials. Missing services, procedures or independent
            inputs remain uncovered. Shutting down all shared hosts is a different failure. */
    }
    verification def <'HL-VC-TIER0-RECOVERY'> assessTier0Recovery {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::tier0Recovery; }
        doc Method /* Demonstration in an authorized isolated recovery environment; not executed. */
        doc Setup /* Enumerate commissioned Tier 0 subjects, accepted procedures and independent
            retained inputs. Agree acceptance probes and failure bounds; isolate Tier 1 and Tier 2. */
        doc Action /* Restore each selected Tier 0 subject onto the declared clean target using
            its independent recovery route. Record all retrievals and dependencies. */
        doc Acceptance /* Each commissioned subject meets its agreed functional probes without
            using Tier 1 or Tier 2. Missing subjects, procedures, inputs or observations remain
            uncovered; a partial restoration cannot establish complete Tier 0 recovery. */
    }
    verification def <'HL-VC-TIER1-RECOVERY'> assessTier1Recovery {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::tier1Recovery; }
        doc Method /* Demonstration in an authorized isolated recovery environment; not executed. */
        doc Setup /* Enumerate commissioned Tier 1 subjects, independent inputs and agreed
            functional probes. Keep necessary Tier 0 providers available and isolate Tier 2. */
        doc Action /* Restore the selected Tier 1 subjects on the declared clean targets and
            record the actual resource, software, trust and state dependencies. */
        doc Acceptance /* Each commissioned subject meets its agreed functional probes without
            using Tier 2. Missing or failed variants remain incomplete; no execution is claimed. */
    }

    verification def <'HL-VC-MANUAL-COMPLETE-HOST-LOSS-RECOVERY'> assessCompleteHostLossRecovery {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        in item observations : RecoveryAccessArchitecture::CompleteHostLossRecoveryObservations;
        objective {
            doc /* Assess the timed manual recovery of the agreed scope after complete host loss
                through independent access, restored operation and a newly proven recovery point. */
        }
        doc Method /* Planned demonstration and inspection. Declare selected tier and dataset
            scopes, persistently fenced former writers, original access and accepted limits.
            Use a separately authorized isolated target, independently read compatible inputs,
            prepare replacement storage without writing surviving media, and reconcile original
            bootstrap disks, inventory, state, keys and versioned inputs. Observe supply, logs and
            original trust before testing each selected tier in order. Separate preserved original
            log evidence from the new recovery events. */
        doc Acceptance /* Record observations supporting readyForApprovedWriterHandoff before
            resuming the existing approved writer of each exact state. Record original identity
            and state, positive and denied access, evidence and service content, observed recovery
            time and point, and missing data. Take new backup sets and prove an isolated restore
            before retiring original sets. All applicable observations must support recoveryAccepted.
            Failed integrity, identity or storage checks keep affected replacements isolated.
            An unproved next recovery point keeps the old sets and leaves completion open.
            This case records no run or whole-site result. */
    }
    dependency <'HL-VC-MANUAL-RECOVERY-USE-CASE'> 'Assesses the selected complete-host-loss scenario'
        from assessCompleteHostLossRecovery to RecoveryAccessArchitecture::restoreAfterCompleteHostLoss;
    dependency <'HL-VC-MANUAL-RECOVERY-ACCESS'> 'Reuses independent compatible-set and custody checks'
        from assessCompleteHostLossRecovery to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
    dependency <'HL-VC-MANUAL-RECOVERY-FOUNDATION'> 'Reuses independent bootstrap checks'
        from assessCompleteHostLossRecovery to FoundationVerificationCases::assessFoundationBootstrap;
    dependency <'HL-VC-MANUAL-RECOVERY-TIER0'> 'Reuses the selected Tier 0 restore probes'
        from assessCompleteHostLossRecovery to assessTier0Recovery;
    dependency <'HL-VC-MANUAL-RECOVERY-TIER1'> 'Reuses the selected Tier 1 restore probes'
        from assessCompleteHostLossRecovery to assessTier1Recovery;
    dependency <'HL-VC-MANUAL-RECOVERY-APPROVED-WRITER'> 'Reuses the restored authority and safe writer check'
        from assessCompleteHostLossRecovery to HomelabChangeVerification::assessAcceptedChangeRecovery;
}
