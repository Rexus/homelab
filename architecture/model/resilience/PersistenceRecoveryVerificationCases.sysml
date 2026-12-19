package PersistenceRecoveryVerificationCases {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import HomelabLogicalArchitecture::Homelab;
    private import ControlServicesProductArchitecture::SynchronousPostgreSQL;
    private import HomelabTrustAndEvidenceContracts::CompatibleRecoverySet;

    doc /* The Control data owner selects one recovery point per product. A verified
        independent copy covers loss of the source. It cannot replace synchronous
        commit, writer fencing or the acknowledged-write check after one host loss. */

    constraint def <'HL-PERSISTENCE-POINT'> RecoveryPointUsable {
        in expectedSource : String;
        in observedSource : String;
        in approvedSet : String;
        in observedSet : String;
        in backupMode : String;
        in earliestSeconds : Integer;
        in latestSeconds : Integer;
        in targetSeconds : Integer;
        in eventSeconds : Integer;
        in allowedLossSeconds : Integer;
        in verifiedBase : Boolean;
        in continuousWal : Boolean;
        in independentAccess : Boolean;
        in compatibleInputs : Boolean;
        expectedSource != "" and expectedSource == observedSource and
            approvedSet != "" and approvedSet == observedSet and
            verifiedBase and independentAccess and compatibleInputs and
            earliestSeconds >= 0 and earliestSeconds <= targetSeconds and
            targetSeconds <= latestSeconds and targetSeconds <= eventSeconds and
            eventSeconds - targetSeconds <= allowedLossSeconds and
            ((backupMode == "files" and earliestSeconds == latestSeconds) or
             (backupMode == "object" and continuousWal))
    }

    action def <'HL-FN-PERSISTENCE-RECOVERY'> CheckPersistenceRecovery {
        ref part database : SynchronousPostgreSQL;
        in item candidate : CompatibleRecoverySet;
        in attribute expectedSource : String;
        in attribute observedSource : String;
        in attribute approvedSet : String;
        in attribute observedSet : String;
        in attribute backupMode : String;
        in attribute earliestSeconds : Integer;
        in attribute latestSeconds : Integer;
        in attribute targetSeconds : Integer;
        in attribute eventSeconds : Integer;
        in attribute allowedLossSeconds : Integer;
        in attribute verifiedBase : Boolean;
        in attribute continuousWal : Boolean;
        in attribute independentAccess : Boolean;
        in attribute compatibleInputs : Boolean;
        in attribute authorizedIsolatedTarget : Boolean;
        in attribute freshClaimsQualified : Boolean;
        in attribute restoredPointMatches : Boolean;
        in attribute applicationRecordsMatch : Boolean;
        out attribute pointUsable : Boolean = RecoveryPointUsable(expectedSource, observedSource,
            approvedSet, observedSet, backupMode, earliestSeconds, latestSeconds, targetSeconds,
            eventSeconds, allowedLossSeconds, verifiedBase, continuousWal, independentAccess, compatibleInputs);
        out attribute recoveredDataConfirmed : Boolean = pointUsable and authorizedIsolatedTarget and
            freshClaimsQualified and restoredPointMatches and applicationRecordsMatch;
        doc Inputs /* Use private identities for the original cluster, namespace, database,
            PostgreSQL system identifier and archive location. Match the candidate to its
            independently approved set ID. Compare UTC epoch seconds from one incident.
            Measure permitted data loss against the owner's recovery point objective.
            A completed files set supplies one endpoint. An object base supplies a range
            only with verified WAL continuity through the requested point. Missing evidence
            leaves the check open. Never invent zero timestamps or default objectives. */
        doc Boundary /* A usable point alone grants no write. Before restoring require an
            authorized clean target and qualified volumes. Verify the actual replay point
            and the application owner's known records afterwards. Recheck on source,
            archive mode, storage class, image, trust, target or schema changes. */
    }
    dependency <'HL-PERSISTENCE-INPUTS'> from CheckPersistenceRecovery::candidate
        to RecoveryAccessArchitecture::'Authorized recovery path'::'Independent retained copy';
    dependency <'HL-PERSISTENCE-AUTHORITY'> from CheckPersistenceRecovery::authorizedIsolatedTarget
        to RecoveryAccessArchitecture::'Authorized recovery path'::'Authorize restore';
    dependency <'HL-PERSISTENCE-VOLUMES'> from CheckPersistenceRecovery::freshClaimsQualified
        to ControlServicesProductArchitecture::assessCnpgClaimStorage;

    action <'HL-FN-KEYCLOAK-PERSISTENCE'> inspectKeycloak : CheckPersistenceRecovery {
        ref part :>> database = ControlServicesProductArchitecture::identityDatabase;
    }
    action <'HL-FN-NETBOX-PERSISTENCE'> inspectNetBox : CheckPersistenceRecovery {
        ref part :>> database = ControlServicesProductArchitecture::inventoryDatabase;
    }
    allocation <'HL-PERSISTENCE-KEYCLOAK-OWNER'> allocate inspectKeycloak to
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Recovery;
    allocation <'HL-PERSISTENCE-NETBOX-OWNER'> allocate inspectNetBox to
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Recovery;

    verification def <'HL-VC-PERSISTENCE-RECOVERY'> assessPersistenceRecovery {
        subject system : Homelab;
        objective { verify HomelabRecoveryRequirements::tier0Recovery; }
        doc Method /* Establish source claims and their actual physical backing before
            loss. Retain the mappings independently. Compare source and target failure
            domains against the selected loss. Trace each new PVC to its PV, CSI volume,
            provider, devices and physical host. Exclude reused live claims. Reconcile
            all selected members and storage capacity, including any staging volume.
            Prove access without Tier 1 or Tier 2 and preserve the original source.
            Refuse an incomplete set, wrong database, stale point or changed target. */
        doc Acceptance /* Record recovered data, application return and renewed protection
            separately. Verify a fresh independent restore from the recovered writer.
            Apply the original incident clocks for service and protection. Preserve SLA
            misses and report missing data even after later repair. No automatic cutover. */
    }
    dependency <'HL-PERSISTENCE-COMPATIBILITY'> from assessPersistenceRecovery
        to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
    dependency <'HL-PERSISTENCE-SLA'> from assessPersistenceRecovery
        to HomelabRecoveryVerificationCases::assessFailureRestoration;
    dependency <'HL-PERSISTENCE-POINT-CHECK'> from assessPersistenceRecovery to CheckPersistenceRecovery;

    verification <'HL-VC-KEYCLOAK-PERSISTENCE'> checkKeycloakRecovery : assessPersistenceRecovery {
        subject system : Homelab = HomelabLogicalArchitecture::context.homelab;
        ref action observation : CheckPersistenceRecovery = inspectKeycloak;
        doc /* Match the original realm, client and role mappings. Reconcile external
            credentials and revoked grants before allowing sign-in. */
    }
    dependency <'HL-PERSISTENCE-IDENTITY-STATE'> from inspectKeycloak
        to HomelabControlWriteCoverage::'Keycloak identity state';
    dependency <'HL-PERSISTENCE-IDENTITY-FILES'> 'For a selected physical file set'
        from checkKeycloakRecovery to ControlApplicationsReference::assessKeycloakFileRecovery;
    verification <'HL-VC-NETBOX-PERSISTENCE'> checkNetBoxRecovery : assessPersistenceRecovery {
        subject system : Homelab = HomelabLogicalArchitecture::context.homelab;
        ref action observation : CheckPersistenceRecovery = inspectNetBox;
        doc /* Check known inventory and IPAM records. When media is commissioned,
            require a consistent matching media point and verify referenced bytes.
            Database recovery alone leaves media and application recovery open. */
    }
    dependency <'HL-PERSISTENCE-INVENTORY-STATE'> from inspectNetBox
        to HomelabControlWriteCoverage::'NetBox inventory state';
    dependency <'HL-PERSISTENCE-INVENTORY-FILES'> 'For selected paired files and media'
        from checkNetBoxRecovery to ControlApplicationsReference::assessNetBoxPairedRecovery;

    case <'HL-VAL-PERSISTENCE-RECOVERY'> validatePersistenceRecovery {
        subject system : Homelab = HomelabLogicalArchitecture::context.homelab;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the owner identify missing changes, recognize the recovered
                application data and decide whether use can safely resume? */
        }
        doc /* Record each owner's judgment separately. A usable database with stale
            permissions or missing attachments can still be unacceptable. */
    }
    dependency <'HL-PERSISTENCE-VAL-IDENTITY'> from validatePersistenceRecovery to checkKeycloakRecovery;
    dependency <'HL-PERSISTENCE-VAL-INVENTORY'> from validatePersistenceRecovery to checkNetBoxRecovery;
}
