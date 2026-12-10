package HomelabRecoveryVerificationCases {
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
            acknowledgments in an independent observer outside the host being failed. */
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
    verification def <'HL-VC-CONTROL-AUDIT-RECEIPT'> assessAuditRequiredControlWrites {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::controlAuditReceipt; }
        doc Method /* Planned correlated write, receipt and fault observations in a separately
            authorized isolated environment. No implementation or result is assumed. */
        doc Setup /* Enumerate commissioned audit-required operations and actual success interfaces.
            Identify the durable state/outcome and pending-evidence boundaries, operation and
            event identities, independent receipt authority and qualified host failure domains.
            Record state commits, protected originals, receipts and client-visible results with
            an observer that survives the subject host failure. */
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
    dependency <'HL-VC-AUDIT-RECEIPT-INTAKE'> 'Assesses independent receipt issuance'
        from assessAuditRequiredControlWrites to HomelabTrustAndEvidenceContracts::acceptEvidence;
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
}
