package VaultTransitUnsealRealization {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import ThreeHostBaseline::VaultTopology;

    item def TransitUnwrapRequest {
        doc /* One authorized startup request about the protected root-key material read
            from the original service state. The operation depends on the named seal key.
            Represent authorization and correlation here without storing token or key values. */
    }

    item def TransitUnwrapResult {
        attribute originalRequestMatched : Boolean;
        attribute operationSucceeded : Boolean;
        doc /* Successful completion supplies the material needed by Vault's internal
            unseal mechanism. Return a failure when the operation cannot complete. */
    }

    port def TransitSealClient {
        out item request : TransitUnwrapRequest;
        in item result : TransitUnwrapResult;
    }
    port def TransitSealProvider {
        in item request : TransitUnwrapRequest;
        out item result : TransitUnwrapResult;
    }

    item def VerifiedProviderTrust {
        doc /* Accepted provider endpoint identity, server name and trust anchor, sourced
            before the starting Vault becomes usable. The seal connection verifies TLS. */
    }
    item def ScopedTransitAuthorization {
        doc /* Renewable credential for the accepted Transit key's encrypt/decrypt scope.
            Independent custody supplies the credential before Vault startup. Application
            secret clients cannot use it to obtain direct authority over the provider. */
    }
    item def OriginalSealAndStateRecovery {
        doc /* Independently retained provider key and recoverable provider state, together
            with original consumer snapshots and scoped credential recovery inputs. Vault
            recovery shares authorize recovery operations but cannot replace the original
            auto-unseal key. Site keys and recovery material stay with their custodians. */
    }

    calc def <'HL-TRANSIT-STARTUP-ADMISSION'> transitStartupPermitted {
        in startingVaultIdentity : String;
        in transitVaultIdentity : String;
        in independentProviderRecovery : Boolean;
        in providerReady : Boolean;
        in providerTlsVerified : Boolean;
        in credentialAndKeyScopeAccepted : Boolean;
        return permitted : Boolean = startingVaultIdentity != "" and transitVaultIdentity != "" and
            startingVaultIdentity != transitVaultIdentity and independentProviderRecovery and
            providerReady and providerTlsVerified and credentialAndKeyScopeAccepted;
        doc /* Independent provider recovery includes its own seal, credentials, data,
            trust, and required runtime. It cannot require the consuming Vault or a
            runtime whose startup depends on that Vault. Distinct names alone are
            insufficient to establish the independence finding. */
    }
    calc def <'HL-TRANSIT-STARTUP-COMPLETION'> transitUnsealCompleted {
        in admissionAccepted : Boolean;
        in returned : TransitUnwrapResult;
        return completed : Boolean =
            admissionAccepted and returned.originalRequestMatched and returned.operationSucceeded;
        doc /* An upstream failure or uncertain result leaves a restarting member sealed.
            This startup check provides no Raft quorum, write acceptance or site HA result. */
    }

    part def VaultSealStartup {
        port transit : TransitSealClient;
    }
    part def IndependentTransitVault {
        port transit : TransitSealProvider;
    }
    part def VaultTransitReference;

    part <'HL-TRANSIT-REFERENCE'> 'Vault Transit unseal alternative' : VaultTransitReference {
        ref part <'HL-TRANSIT-CONTROL-SERVICE'> 'Control Vault service' : VaultTopology =
            ControlServicesProductArchitecture::secretService;
        part <'HL-TRANSIT-SEALED-MEMBER'> 'Restarting Vault · sealed' : VaultSealStartup;
        ref part <'HL-TRANSIT-PROVIDER'> 'Independent Vault Transit provider' : IndependentTransitVault {
            doc /* Existing, separately commissioned provider. No site instance, installation,
                backing hardware or automatic failover is selected by this reference. */
        }
        item <'HL-TRANSIT-TRUST'> 'Provider identity and CA' : VerifiedProviderTrust;
        item <'HL-TRANSIT-CREDENTIAL'> 'Scoped Transit credential' : ScopedTransitAuthorization;
        ref item <'HL-TRANSIT-RECOVERY'> 'Independent original recovery inputs' : OriginalSealAndStateRecovery;

        dependency <'HL-TRANSIT-STARTUP-SCOPE'> 'Vault member startup'
            from 'Restarting Vault · sealed' to 'Control Vault service';
        dependency <'HL-TRANSIT-TRUST-USE'> 'Verifies provider TLS'
            from 'Restarting Vault · sealed' to 'Provider identity and CA';
        dependency <'HL-TRANSIT-CREDENTIAL-USE'> 'Uses independently available scope'
            from 'Restarting Vault · sealed' to 'Scoped Transit credential';
        dependency <'HL-TRANSIT-PROVIDER-RECOVERY'> 'Recover provider independently'
            from 'Independent Vault Transit provider' to 'Independent original recovery inputs';
        dependency <'HL-TRANSIT-SERVICE-RECOVERY'> 'Recover original state and seal inputs'
            from 'Control Vault service' to 'Independent original recovery inputs';
        flow <'HL-TRANSIT-UNWRAP-REQUEST'> 'Authorized unwrap over verified TLS'
            from 'Restarting Vault · sealed'.transit.request to 'Independent Vault Transit provider'.transit.request;
        flow <'HL-TRANSIT-UNWRAP-RESULT'> 'Correlated result or failure'
            from 'Independent Vault Transit provider'.transit.result to 'Restarting Vault · sealed'.transit.result;

        doc Selection /* S2 is an unselected startup realization. The accepted Control
            Vault reference keeps independently held Shamir unseal shares. The standalone
            bootstrap role uses its own Vault address and protected controller inputs.
            The Kubernetes variant consumes a separately owned seal Secret and trust mount.
            Both Transit realizations must recover the provider before the dependent Vault. */
    }

    verification def <'HL-VC-TRANSIT-STARTUP'> assessIndependentTransitStartup {
        subject reference : VaultTransitReference = 'Vault Transit unseal alternative';
        objective { doc /* Qualify startup and recovery of a separately proposed Transit seal. */ }
        doc Method /* Planned. Record actual service identities, dependency chains, credential
            owner, trusted TLS identity, original key, provider and consumer recovery copies.
            Refuse direct self-reference, indirect dependence, missing key or credential and
            wrong peer identity. Test authentic operation, provider loss and recovery on
            an independently authorized disposable configuration. */
        doc Acceptance /* Record matched operation result and observed unseal, and verify
            that downstream secret clients cannot take on the seal credential. Recover the
            original provider and then consumer from approved records. Planned migration
            reviews prior and target seal availability separately and leaves the existing
            Shamir baseline until authorized. One-host-loss durability needs its own case. */
    }
    dependency <'HL-TRANSIT-VERIFY-TIER0'> 'Relates to independent Tier 0 recovery'
        from assessIndependentTransitStartup to HomelabRecoveryVerificationCases::assessTier0Recovery;
}
