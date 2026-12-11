package RecoveryAccessArchitecture {
    doc /* Repository recovery access design. An independent retained copy and compatible authorized
        restore are distinct from workload replication and from an observation of successful
        recovery. */

    port def CustodiedRecoveryInputsInput { in item payload : HomelabTrustAndEvidenceContracts::RecoveryMaterial; }
    port def CustodiedRecoveryInputsOutput { out item payload : HomelabTrustAndEvidenceContracts::RecoveryMaterial; }
    port def RecoverySetInput { in item payload : HomelabTrustAndEvidenceContracts::CompatibleRecoverySet; }
    port def RecoverySetOutput { out item payload : HomelabTrustAndEvidenceContracts::CompatibleRecoverySet; }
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
        ref part <'HL-REC-ACCESS-CUSTODY'> 'Offline custody' : HomelabLogicalArchitecture::RecoveryCustody =
            HomelabLogicalArchitecture::context.homelab.'Offline custody' {
            doc /* Authorized access to independent recovery inputs. Root signing key stays under
                offline custody. */
            port custodiedRecoveryInputsOut : CustodiedRecoveryInputsOutput;
        }
        part <'HL-REC-ACCESS-WRITER'> 'Approved tier writer' {
            doc /* Tier 0, Tier 1 or Tier 2 restores its authorized scope, with evidence of a
                compatible set. */
            port recoverySetIn : RecoverySetInput;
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
        flow <'HL-REC-ACCESS-R3'> 'Authorized recovery inputs'
            from 'Offline custody'.custodiedRecoveryInputsOut.payload
            to 'Approved tier writer'.custodiedRecoveryInputsIn.payload;
        flow <'HL-REC-ACCESS-R4'> 'Scoped restore'
            from 'Approved tier writer'.restoreOperationOut.payload
            to 'Isolated restore target'.restoreOperationIn.payload;
    }
}
