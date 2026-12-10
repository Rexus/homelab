package HomelabRecoveryRequirements {
    doc /* Intended recovery guardrails retained from the existing dependency rule at
        docs/08-reference/capabilities/02-organization/01-tier-ownership.md. They were missing from the
        first foundation's narrower Identity/intake operating case. Owner-reviewed host-loss
        and Control durability obligations were added on 2026-12-05. No numeric RTO, inventory,
        satisfaction assertion or executed recovery verdict is invented here. */
    requirement <'HL-REQ-TIER0-RECOVERY'> tier0Recovery : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Homelab shall support recovery of its commissioned Tier 0 services without
                relying on Tier 1 or Tier 2 services. */
        }
        doc Status /* Inherited intended obligation. Per-service recovery procedures, independent
            inputs and acceptance observations remain to be commissioned for a site. */
    }
    requirement <'HL-REQ-TIER1-RECOVERY'> tier1Recovery : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Homelab shall support recovery of its commissioned Tier 1 services without
                relying on Tier 2 services. */
        }
        doc Status /* Inherited intended obligation; site coverage is not yet demonstrated. */
    }
    requirement <'HL-REQ-CONTROL-WRITES'> controlWriteDurability : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Following failure of any one physical host from the accepted healthy
                configured topology, Homelab shall preserve every successfully acknowledged
                persistent Control write, including writes acknowledged during the resulting
                degraded operation until repair. If required durability cannot be established,
                Homelab shall not acknowledge the write as successful. */
        }
        doc Scope /* Control means commissioned Tier 0 persistent control services and their
            authoritative datasets, including but not limited to Control KaaS-hosted PostgreSQL
            and secrets. Loss of acknowledged writes is zero for this single-host failure
            boundary. Independent backups cover different faults; simultaneous additional
            failures, corruption and site loss require their own assessed recovery contracts. */
        doc SourceStatus /* Explicit owner decision, 2026-12-05; accepted to-be obligation.
            HomelabControlWriteCoverage identifies the reference dataset owners and success
            boundaries. The actual commissioned inventory, implementation and site evidence
            remain to be qualified. No satisfaction or runtime verdict. */
    }
    requirement <'HL-REQ-CONTROL-AUDIT-RECEIPT'> controlAuditReceipt : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* For a persistent Control write classified by its owning policy as audit-required,
                Homelab shall acknowledge success only after the operation itself meets
                controlWriteDurability and the acknowledging service verifies the independent
                Tier 0 logging receipt for that operation's committed terminal outcome.
                The receipt shall identify the protected original and attest to durable acceptance
                under the same one-host-loss boundary, including the permitted degraded state. */
        }
        doc Scope /* Bind the durable operation outcome to its pending audit evidence in the
            same protected change or through a qualified reconciliation path that recovers the
            exact terminal evidence after a crash. A timeout is uncertain; resolve the same
            operation and event without applying the mutation again.
            An intent, local audit queue, transport acknowledgment or retention checkpoint is
            not the independent terminal-outcome receipt. Service-specific audit classifications
            and the implementation of persistent correlation remain to be qualified. */
        doc Timing /* A short pause for these writes during logging failover is acceptable.
            A pending receipt yields a pending/retryable or reconciled uncertain outcome without
            a success acknowledgment. The owner accepted this boundary on 2026-12-06.
            The timing limit, protocol, storage product and runtime evidence remain open. */
    }
    constraint def <'HL-CONTROL-AUDIT-SUCCESS-GATE'> AuditRequiredControlSuccess {
        in attribute stateDurabilityVerified : ScalarValues::Boolean;
        in attribute receiptAuthorityVerified : ScalarValues::Boolean;
        in attribute operationIdentity : ScalarValues::String;
        in attribute terminalEventIdentity : ScalarValues::String;
        in attribute terminalContentIdentity : ScalarValues::String;
        in attribute expectedProducerIdentity : ScalarValues::String;
        in attribute expectedScopeIdentity : ScalarValues::String;
        in item receipt[0..1] : HomelabTrustAndEvidenceContracts::DurableEvidenceReceipt;
        doc /* True permits success. Derive the expected identities from the service's durable
            terminal outcome and the configured independent logging scope. Assessment inputs
            come from the acknowledging boundary's state and receipt verification, including
            trusted authority and qualified acceptance, rather than caller claims.
            An absent, unverified or unrelated receipt leaves success blocked. */

        stateDurabilityVerified and receiptAuthorityVerified and
            (if SequenceFunctions::size(receipt) == 1 ?
                (receipt.operationIdentity == operationIdentity and
                    receipt.eventIdentity == terminalEventIdentity and
                    receipt.contentIdentity == terminalContentIdentity and
                    receipt.authenticatedProducerIdentity == expectedProducerIdentity and
                    receipt.receiverScopeIdentity == expectedScopeIdentity)
                else false)
    }
    requirement <'HL-REQ-KAAS-HOST-LOSS'> kaasHostLoss : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Following failure of any one shared physical host, Homelab shall retain
                or restore the accepted API/control functions of Lab, Services and Control
                KaaS with a surviving quorum in each selected cluster configuration until repair. */
        }
        doc Baseline /* ThreeHostBaseline selects three members per KaaS on three distinct
            hosts and permits two surviving members until repair. Other configurations must
            meet the same any-one-host-loss obligation; changing counts does not waive it. */
        doc Timing /* For Control, the owner accepts a few minutes of automatic failover interruption;
            an exact maximum duration and per-service functional probes remain to be agreed.
            Do not invent a numeric deadline or claim a timing pass. This does not promise
            continuous availability of every workload or a fourth spare physical host. */
        doc SourceStatus /* Accepted owner direction, 2026-12-05. Placement, surviving capacity,
            endpoints and failure observations remain unverified. */
    }
    requirement <'HL-REQ-CONTROL-LAB-INDEPENDENCE'> controlLabIndependence : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* During unavailability of Lab KaaS and its hosted services, Homelab shall
                retain operation and recovery capability of its commissioned Control services
                without using Lab execution, state, software retrieval or startup credentials. */
        }
        doc Scope /* Shared Proxmox, storage and network providers remain available in this
            scenario. Logical Lab loss is distinct from failure of every shared physical host.
            Controlled intake interfaces and planned update supply remain permitted. */
        doc SourceStatus /* Explicit owner decision, 2026-12-05. Site service probes and failure
            window remain open; the narrower Identity/intake guardrail remains unchanged. */
    }
    dependency <'HL-RECOVERY-GUARD0'> 'Tier 0 recovery responsibility'
        from HomelabCapabilityArchitecture::OperationsAndRecovery::Recovery to tier0Recovery;
    dependency <'HL-RECOVERY-GUARD1'> 'Tier 1 recovery responsibility'
        from HomelabCapabilityArchitecture::OperationsAndRecovery::Recovery to tier1Recovery;
    dependency <'HL-DURABILITY-PLATFORM'> 'Shared platform durability responsibility'
        from HomelabLogicalArchitecture::Homelab::'Shared platform' to controlWriteDurability;
    dependency <'HL-CONTROL-AUDIT-DURABILITY'> 'Audit-required writes also preserve committed state'
        from controlAuditReceipt to controlWriteDurability;
    dependency <'HL-CONTROL-AUDIT-GATE-CONTRACT'> 'Correlated durable success predicate'
        from controlAuditReceipt to AuditRequiredControlSuccess;
    dependency <'HL-CONTROL-LAB-GUARD'> 'Control independence responsibility'
        from HomelabLogicalArchitecture::Homelab::'Control KaaS' to controlLabIndependence;
}
