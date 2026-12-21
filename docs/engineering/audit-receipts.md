# Independent durable audit receipts

A service may report success for an audit-required write only when it can recover the
committed change **and** show that independent Protected Logging durably accepted its
exact terminal event. Losing a reply changes what the caller knows. It does not undo
the change. [Reconcile the original case](../operations/06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt)
before closing it.

## Which operations use this decision?

| Scope | Owner and current boundary |
| --- | --- |
| Infrastructure CA | `issuer.issue` includes new and replacement leaves. `issuer.revoke` binds the original serial and CA generation. The [audited OpenXPKI selection](../reference/openxpki.md#select-independent-issuer-receipts) couples the native writer and workflow gate to this client. Qualify deployment and all five routes separately. |
| SSH authority | `ssh-issuer.enroll`, `ssh-issuer.issue` and `ssh-issuer.withdraw` use the [issuer registry](../../tier-0/ansible/roles/ssh_issuer/files/ssh_issuer.py) and shared receipt client in the audited selection. One event covers both jump and target serials for a paired route. |
| Administrator verifier | `admin-approval.switch`, `admin-approval.root-shell` and `admin-approval.retire` use the [approval registry](../../tier-0/ansible/roles/admin_approval/files/admin_approval.py). A root assessment does not enable execution. Retirement-only registries cover just the last operation. |
| Enforcing host | [Target receipts](#prepare-an-enforcing-target) bind `target.authorize` to a switch or one exact diagnostic and `session.terminate` to observed closure. Check the root route as blocked. A broker assessment cannot enable execution. |
| Realm | `keycloak.withdraw` binds each selected passwordless credential removal, online session termination and account disablement to a PostgreSQL change and independent administrator evidence. |
| Workstation | `workstation.withdraw` binds removal of a UID's pair to the active mapping shared by console login and GDM. Both [withdrawal writers](#prepare-the-withdrawal-writers) require explicit selection. |
| Outside this selection | Classify additional writers and bypasses before admission. Directory administration, other realm changes, offline ceremony actions and secret changes have no implicit coverage here. |
| Ordinary security events | The [protected event check](operations-evidence.md#trust-and-identity-event-correlation) checks source and delivery. A journal entry, TLS delivery, collector acknowledgment, NAS copy or later replay cannot grant operation success. |
| Recording a receipt | The independent authority commits the original and indexes in its own transaction. There is no recursive receipt request. |

The [system obligation](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml)
`HL-REQ-CONTROL-AUDIT-RECEIPT` governs the
[exchange](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml)
`HL-EVIDENCE-RECEIPT-EXCHANGE`. [Protected Logging](../../architecture/model/cloud-service-management/operations/ProtectedLoggingFunctionalArchitecture.sysml)
reviews the exchange in `HL-FN-PL-RECEIPT`. [Identity](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
owns `HL-RC-RETIRE` and uses that contract. The receiver has no authority to declare
another service's database durable.

The [selected operation view](../operations/06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt)
connects both owners to the same authority. Each native `SensitiveOperation` identifies
the producer, operation kind, permitted terminal decision and entry paths. Treat these
as reference identities. Review a new selection for different producers or additional
writers. The same producer can own several operations. Each entry route needs its own
positive exercise or an observed denial, including disabled alternatives.

## Compare coverage with the selected model

The native inspector reads the two selected collections into `sensitiveOperations`
in the [publication manifest](../../architecture/generated/manifest.json). From the
Homelab root use the [offline checker](../../scripts/skyview/check_sensitive_operations.py).

```bash
python3 scripts/skyview/check_sensitive_operations.py --list
python3 scripts/skyview/check_sensitive_operations.py \
  --authority "$authority" --observations "$observations" --max-age-seconds "$age"
```

Use the reviewed, freshly published checkout. List mode shows the selection digest,
paths, required denials, withdrawal flags and authority voters. Supply an owner-only
export of the receiver's `scope` and `producers`
map, the independent observations below and a positive age limit in seconds from
the evidence policy. Never export private keys. Compare every authority replica.
One missing route, unreviewed alternate writer, extra grant or changed terminal
decision blocks the combined result. Repeated certificate pins for one producer
must carry identical rights during rotation. A missing operation cannot disappear
by filtering the observation set.

The observations object has `selectionSHA256`, `scope` and `paths`. Use one record
per distinct `(kind, path)` and the exact names printed by `--list`.

| Record | Required data from the independent exercise |
| --- | --- |
| Every route | `kind`, `path`, integer Unix seconds `observedAt`, `evidenceSHA256` of the retained exercise, `bypassDenied` set to true and `result`. Use `blocked` for a route observed to deny admission. Include no terminal fields for that result. |
| Positive path | Set `result` to `acknowledged`. Include the decoded `terminal` and exact `receipt` described below. Each exercise needs its own operation, event and receipt. Require `order` equal to `["ownerCommit","independentCommit","receiptVerified","reportedSuccess"]`. |
| Positive findings | Require true Boolean `effectVerified`, `witnessVerified`, `liveResponseVerified`, `recoveryVerified`, `releaseChecked` and `replayChecked`. Inspect retained originals, expiry and changed-authority refusals, response timing, replay and loss recovery independently. |

The scope comparison requires at least one positive path per operation and checks
the other reported denials. A path in `requiredBlockedPaths` must stay blocked.
The broker can assess a root request. The enforcing host must refuse the root shell.
The checker matches the submitted records to the model and rights. It cannot
authenticate an offline receipt, prove that observations are genuine, enumerate
hidden writers or authorize a release. `runtimeQualification` stays `unassessed`.
Site admission requires independent observations and owner acceptance per path.

## Verify audit continuity

Use the [operations procedure](../operations/06-resilience/protected-logging.md#review-an-authority-outage)
to review a separately authorized exercise. Keep the private records outside Git.
Run the [offline comparison](../../scripts/skyview/check_audit_continuity.py) from the
Homelab root in Bash using the same two exports, plus the continuity record.

```bash
python3 scripts/skyview/check_audit_continuity.py \
  --authority "$authority" --observations "$observations" \
  --exercise "$exercise" --max-age-seconds "$age"
```

For `HL-VC-PL-AUDIT-CONTINUITY` every enabled route must succeed in normal operation.
The selected twelve operations have nineteen enabled paths and one mandatory refusal.
Run all four bypass checks against **each** path, including the disabled path. During
each fault, exercise one enabled route per operation with a fresh original. Never
reuse operation, event or receipt identities across trials.

The [synthetic example](../../tests/test_audit_continuity.py) builds the complete
JSON shape. Use exact field names and no extra fields. Set `selectionSHA256` from
`--list`. Bind `authoritySHA256` and `observationsSHA256` to the corresponding
parsed objects using SHA-256 of the [client's canonical JSON](../../tier-0/ansible/roles/audit_receipt/files/audit_receipt.py).
The remaining fields are `bypass`, `singleLoss` and `quorumLoss`. Each bypass,
phase and trial needs integer Unix seconds `observedAt` and `evidenceSHA256` for
its retained observations. Use lowercase hexadecimal digests.

| Record | What the reviewer must establish |
| --- | --- |
| `bypass` | One row per `kind`, `path` and `attempt`. Cover `direct-write`, `wrong-producer`, `alternate-release` and `conflicting-replay`. Require `decision` equal to `refused` and zero additional `mutations`, `acceptances` and `releases`. Inspect the owner, authority and consumer independently. |
| Every phase | Give the accountable `owner`, approved `planSHA256`, positive `serviceBudgetSeconds` and `protectionBudgetSeconds`. Measure both from `startedAt`. Record `serviceAt` when receipts can be confirmed and `protectedAt` when all selected voters and history are requalified. Record `available` at loss and `restored` at full protection as arrays of voter names. |
| `singleLoss` | Supply one phase per `excluded` voter in time order after normal operation. All other voters remain available. If uninterrupted, set `serviceAt` equal to `startedAt`. Record twelve fresh positive `writes` in the normal path format once service is available and while the voter is absent. Requalify before the next exclusion. |
| `quorumLoss` | After the last exclusion trial, record a minority in `available` and a majority including those survivors in `returned`. Include two arrays of twelve trials, `lost` and `held`. Confirm each original after service returns and before declaring full protection. |
| `history` in each phase | Read back all positive receipts accumulated through this phase, including previous trials. Add `operationIndex` and `eventIndex` to each exact receipt. Both must equal `contentIdentity` joined to `receiptIdentity` with a literal colon. With three voters the final history has 79 receipts. |

For both recovery arrays supply `kind`, `path`, `terminal`, `receipt` and the
observation fields. Record the observed sequence in `order` as an array of names.

* For `lost`, start with `ownerCommit`, `independentCommit`, `replyLost`,
  `quorumLost`, `lookupRefused`. The recovered identity must match the independent
  original recorded in `priorReceiptIdentity`.
* For `held`, start with `quorumLost`, `ownerCommit`, `writeRefused`. Set
  `priorReceiptIdentity` to null.
* Finish both with `quorumRestored`, `receiptVerified`, `evidenceOnly`. Require
  `mutations` equal to one, zero `releases`, false `successWhilePending`, and true
  `effectVerified`, `witnessVerified` and `liveResponseVerified`. Set
  `denialMaintained` to true for withdrawals and null otherwise.

An open comparison exits nonzero. A match establishes consistency of the submitted
records only. Independently validate the evidence, clock, voter identities, failure
domains, originals, policy and SLA budgets. Check for unlisted ingress with each
owner. Record runtime qualification and the operator's acceptance separately.

## Follow one committed outcome

1. The [broker](../../tier-0/ansible/roles/admin_approval/files/admin_approval.py)
   checks the approved identity pair, slot, credential and case. A single owner transaction
   retires the credential and records the request digest, original result, operation ID,
   event ID and canonical terminal bytes. It reads them back before commit. The outcome
   digest binds the request and original retired row, including its key and enrollment
   binding. The credential remains disabled while confirmation is pending.
2. The [receipt client](../../tier-0/ansible/roles/audit_receipt/files/audit_receipt.py)
   checks independent evidence for that commit. It submits `POST /v1/receipts` over
   mutually authenticated TLS 1.3. The request contains `operationIdentity`,
   `eventIdentity`, `contentIdentity`, `authenticatedProducerIdentity`,
   `receiverScopeIdentity` and `terminal`. The last field is standard base64 of
   canonical JSON with `version` 1, `kind`, `status` set to `committed`, `decision`,
   `operationIdentity`, `eventIdentity` and `outcomeIdentity`. Content identity is
   SHA-256 of those exact decoded bytes. Keep personal identifiers, credential material,
   request arguments and case details in protected owner state.
3. The [API](../../tier-0/ansible/roles/audit_receipt/files/authority/main.go)
   authenticates the client certificate, derives the authorized producer and receiver
   scope from private policy, checks the event kind and decision and recomputes content
   identity. It checks the dedicated voting group before and after the
   [store transaction](../../tier-0/ansible/roles/audit_receipt/files/authority/etcd.go).
   Under `/homelab/audit-receipts/v1/`, one create-only transaction writes the original
   with its acceptance ID and both operation and event indexes. One linearizable read
   checks all three keys at the same revision. An exact retry returns the original ID.
   Conflicting reuse, changed membership or inconsistent indexes prevent acknowledgment.
4. A successful response contains the same five identities and `receiptIdentity`.
   The client requires an authenticated live response and checks the current witness
   again. Under the owner lock the broker compares the original, profile and saved
   receipt, verifies the write and rechecks the witness before commit. Only then can it
   return the original result. A copied response alone has no authority. A lost
   response, stale witness or unavailable quorum leaves the case open even on retry.

## Select the authority

The [reference product](../../architecture/model/cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml)
uses one `ReceiptNode` type. Each full clone owns an EL10 OS with an API and one voter.
The three selected occurrences use separate hosts and local data disks. Each API
addresses the same dedicated etcd group outside Control Kubernetes. Keep its credentials,
administration, startup and recovery independent of the serviced applications and `log-1`.
The shared admin VNet only identifies an attachment. Approve narrow producer, peer,
management and store routes separately. Deny direct producer access to the store.

Use the [offline play](../../tier-0/ansible/playbooks/deployment/audit-receipt.yml)
from Tier 0 with the repository Ansible environment and local Go 1.24 or newer.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, ansible/playbooks/deployment/audit-receipt.yml
```

The play builds a private review executable. Optionally add
`-e audit_receipt_config=/absolute/private/authority.json` for local `-check`.
It opens no listener and contacts no store. A separately authorized `-check-cluster`
contacts the configured members. Neither check provisions hosts, authorizes a route
or establishes durable media. Running the binary without a check flag starts a service
and lies outside this review.

Use a private owner-only JSON file and absolute, protected certificate and key paths.
The exact keys are listed below. Keep all site inputs outside the tier payload.

| Authority field | Selection |
| --- | --- |
| `listen`, `scope` | Specific numeric IP and port, and the admitted receiver scope such as `control-audit`. |
| `certificate`, `privateKey`, `clientCA` | Server leaf with endpoint SAN and server authentication use, matching key and dedicated producer CA. |
| `producers` | Map each approved SHA-256 digest of a DER client leaf to an entry such as `{"identity":"admin-broker","kinds":{"admin-approval.retire":["retired"]}}`. Require client authentication use. |
| `etcd.endpoints`, `etcd.memberIds`, `etcd.clusterId` | One distinct HTTPS origin with explicit port per voter. Supply corresponding decimal member ID strings in the same order and the decimal cluster ID string. Check every voter at commissioning. No learners or hidden single-node fallback. |
| `etcd.ca`, `etcd.certificate`, `etcd.privateKey` | Dedicated backend CA and API client credentials. Isolate this trust domain from the producer and server identities. |

Use the [etcd v3 transaction guarantees](https://etcd.io/docs/v3.6/learning/api_guarantees/)
and [majority rules](https://etcd.io/docs/v3.6/faq/) when qualifying the selected release.
The [JSON gateway](https://etcd.io/docs/v3.6/dev-guide/api_grpc_gateway/) cannot use a
client certificate common name for [native role authorization](https://etcd.io/docs/v3.6/op-guide/authentication/rbac/).
Verify effective restrictions on every backend route, including alternate APIs, restores,
deletes and administrative writes. Refuse qualification if another writer can bypass
the admission checks. Test the actual selected versions and TLS paths separately.

## Select the broker and state evidence

For [OpenXPKI](../reference/openxpki.md#select-independent-issuer-receipts), select
`openxpki_audit.profile` before initializing the issuer. Use the same client fields
below. The issuer binds its public generation separately on activation.

For SSH and administrator approval, select `audit` in each owner's private
`policy.json`. The SSH [staging play](../deployment/stage-05-identity/procedures/ssh-issuer.md)
projects `ssh_issuer_audit`. The [administrator broker](../deployment/stage-05-identity/procedures/administrator-elevation.md)
uses schema version 3 for this profile. Separate producer identities, stores and
credentials are required. The audited broker checks the upstream SSH receipt
selection, original enrollment and issued target serial. Use the same receiver
scope and pinned intake CA. The older mutually exclusive `retirement` field
selects schema version 2 and covers retirement alone.
The local profile remains available for isolated exercises. No in-place conversion or
downgrade is provided. Preserve existing counters, withdrawals and approvals. An
existing registry requires a separately reviewed migration and continuity check.

| Profile key | Required value |
| --- | --- |
| `classification`, `producer`, `scope`, `stateStore` | `audit-required`, assigned producer identity, matching intake scope and unique protected registry identity. The reference producers are `ca-1`, `ssh-issuer`, `admin-broker`, `realm`, `workstation` and `target`. |
| `witnessWaitSeconds` | Optional integer from 0 to 120 for a missing witness, default 0. Select a positive wait within the applicable response budget for live issuance. No wait extends a proof, credential or grant deadline. |
| `endpoints` | Two to sixteen distinct HTTPS hostnames with explicit ports, each serving the same authority. Use the three selected names for the reference group. |
| `authorityCAsha256`, `qualificationKeySHA256` | Lowercase SHA-256 hex of the exact PEM bytes in `audit/authority-ca.pem` and `audit/qualification.pem` respectively. |

Under each authority's private home, use an owner-only `audit/` directory with those two public
files, `client.pem` and `client.key`. Use regular single-link owner-only files.
Keep the independent reviewer's private key outside both the broker and receiver.
An external reviewer must independently observe storage and recovery, inspect
the exact commit and bind the observations to the case. A local MariaDB or SQLite commit
alone cannot establish survival of a host loss. The repository supplies a verifier
and disposable test witnesses. Site custody and witness issuance remain open.

The independent observer must see the committed owner record and terminal event under an approved
read-only arrangement and publish the proof atomically before initial release. The
owner releases its write lock while waiting. The bounded wait only covers a missing
file. Invalid proofs fail immediately. A human working from `describe` after a
timeout can support reconciliation only. Without a timely independent witness
service, keep live credential delivery closed.

The private `audit/<operationIdentity>.json` contains exactly `claim` and `signature`.
The signature is standard base64 of an [Ed25519 signature](https://cryptography.io/en/latest/hazmat/primitives/asymmetric/ed25519/)
over the ASCII domain `homelab-control-qualification-v1`, one LF and the canonical
claim. Canonical encoding uses sorted compact JSON keys, ASCII escaping and no trailing
newline. All digests use lowercase SHA-256 hex. A signed claim must include all of the following.

- The five submission identities, `stateStore` and `profileSHA256` over the canonical profile.
- `evidenceSHA256` of the independently retained evidence and integer Unix seconds
  `issuedAt` and `expiresAt`. Check synchronized time and invalidate evidence promptly
  after configuration change, loss of qualification or withdrawal.
- True Boolean findings for `operationDurable`, `outboxDurable`, `writerFenced`,
  `oneHostLossQualified`, `degradedWritesQualified`, `independentIntakeQualified`
  and `noBypassVerified`. A signed assertion still requires the underlying evidence.

## Prepare an enforcing target

Use the [Shared candidate](../deployment/stage-05-identity/procedures/administrator-elevation.md#1-prepare-the-candidates)
on each approved target. Set `host_elevation_audit` to the [client fields](#select-the-broker-and-state-evidence)
with producer `target`, an independent host credential and a unique `stateStore`.
Grant only `target.authorize → authorized` and `session.terminate → terminated`.
Bind the actual target and boot to the admission and witness. Check each host's
credential separately even when receivers use the same producer role.
Protect `audit.json` and the private `audit/` inputs in the target state directory
before `target init`. Compare the approved profile digest to `audit_selection`
in the new `elevation.db`. Missing or changed selections, partial schemas and
local histories with a new profile require investigation. Never reset a registry
to clear an outstanding operation.

The [owner adapter](../../shared/ansible/roles/host_elevation/files/target_receipt.py)
uses the same [receipt client](../../tier-0/ansible/roles/audit_receipt/files/audit_receipt.py)
as the issuer. The local decision, indexed correlation and terminal commit in
one [SQLite write transaction](https://sqlite.org/lang_transaction.html).
Independent review and submission run outside that transaction. Verify the
original owner row, exact terminal, current proof and applicable scope again
before committing the acknowledgment. Check these two boundaries separately.

| Target operation | Evidence and consequence |
| --- | --- |
| Account switch or command | Consume the request first. Compare the approved session, grant, command vector, request hash and deadline against the committed authorization. Only that live invocation can release it. A command also requires the released switch and its receipt. A lost reply leaves the permit spent. |
| Active login termination | Freeze access and reserve the reviewed session before invoking logind. Verify absence and retain its first committed observation and deadline. Check absence again on the reply. A reservation, logind return code or missing credential alone cannot qualify closure. |

Preserve the operator journal, terminal outbox and receipts together. Keep the
local observer independent of the witness signer. Verify that restoration cannot
resurrect a prior approval. Qualify loss of the host and degraded writes explicitly.
Until that evidence exists, keep production privilege release closed and continue
protective withdrawal under its own deadline.

## Prepare the withdrawal writers

Select each writer separately. Enroll distinct producer certificates, scopes
and protected stores at the authority. Require an independent recovery route,
operator attribution, host-loss evidence and denial of alternate writers before
admission. The [withdrawal procedure](../operations/identity-withdrawal.md#confirm-withdrawal-receipts)
keeps the original identities across timeouts.

### Keycloak

1. Qualify Keycloak 26.8.1 with [persistent online sessions](https://www.keycloak.org/server/caching)
   and a dedicated PostgreSQL 16 `keycloak` database. Verify the selected JPA
   tables, session creation times, effective writes and admin events on the actual
   [Admin API](https://www.keycloak.org/docs-api/latest/rest-api/index.html) routes.
   Quiesce writes during installation and upgrades. Separate database ownership
   and schema migrations from the Keycloak runtime. The owner-based starter
   deployment needs a reviewed migration before selection. Restrict the
   runtime to DML without memberships, ownership, database or schema creation,
   table trigger or truncate rights, or control of `session_replication_role`.
2. Install the Tier 0 controller dependencies. In the operator's private
   `authority.json`, add `audit` with the immutable `realm_id`, runtime
   `app_role`, the shared `profile` with producer `realm`, and `database`
   containing the primary's DNS `host`, separate reviewer login `user` and
   `ca_sha256` for the exact database CA PEM. Prepare owner-only `database/`
   with `ca.pem`, `client.pem` and `client.key` beside `audit/`. Require
   mutual TLS, verified hostnames and the writable primary on port 5432.
   Run the worker without PostgreSQL environment overrides.
3. Use a read-only withdrawal review to obtain `policy_sha256`. Compare its
   inputs with the approved issuer, federation, database and profile. Have the
   DBA run the [one-time installation](../../tier-0/ansible/roles/identity_withdrawal/files/realm_receipt.sql)
   from Tier 0 with a protected connection to that database. Set `profile_hash`
   to this **policy** digest, distinct from the review digest and witness profile hash.

   ```bash
   psql -X -v ON_ERROR_STOP=1 -v app_role="${app_role:?}" -v realm_id="${realm_id:?}" \
     -v realm_name="${realm_name:?}" -v federation_id="${federation_id:?}" \
     -v profile_hash="${policy_sha256:?}" -f ansible/roles/identity_withdrawal/files/realm_receipt.sql
   ```

4. Grant the installed `homelab_receipt` role only to the restricted reviewer
   login. Check effective privileges, trigger coverage, failover fencing and
   backup continuity before reopening access. The triggers block migration or
   deletion of selected principals and reassignment of their passwordless
   credentials. Plan such changes separately with the DBA. The [worker](../../tier-0/ansible/roles/identity_withdrawal/files/realm_receipt.py)
   reserves the exact approved selections before any API change. Each
   [trigger](https://www.postgresql.org/docs/16/trigger-definition.html) records
   its effect in the same transaction. A session can also disappear through
   expiry. A disappearing row alone cannot establish administrative logout.
5. For each committed operation, have the independent reviewer correlate the
   exact authorized actor, target, request, successful admin event, current
   denial and unchanged unrelated scope. In `audit/<operationIdentity>.evidence.json`
   include the five submission identities from `--describe`, the corresponding
   `route` (`credential-removal`, `logout` or `disable-user`), true Booleans
   `actorApproved`, `effectAttributed`, `denialVerified` and `unrelatedPreserved`,
   and the digests `adminEventSHA256` and `ownerEvidenceSHA256` of the retained
   private records. Bind the canonical JSON digest of that file to the signed
   claim's `evidenceSHA256`. Refuse ambiguous attribution, including a concurrent
   expiry. Keep raw subjects, credentials and session IDs outside the receipt.

### Workstation

Select the shared profile with producer `workstation` during initial
[enrollment](../deployment/stage-05-identity/procedures/workstation-fido2.md#review-the-workstation).
The [owner](../../shared/ansible/roles/workstation_fido2/files/mapping_receipt.py)
stores the profile and client files under `/etc/homelab-fido2`. Initial
activation establishes the baseline. Each approved removal publishes the
reduced mapping, private record and terminal event together by switching
`current` to their durable generation. Qualify both PAM services against
that path. Review the retained chain and active denial independently before
issuing the witness. Protect the history and receipts against rollback,
including disk restoration and host loss. A local directory alone cannot
prove that protection. Keep enrollment changes, last-user recovery and
desktop session termination under separate controls.

## What survives a missing reply?

The owner commits the mutation, private evidence and terminal event together.
The outbox stores identities and hashes of any newly signed material. It never
stores a reusable SSH certificate, WebAuthn response, access token or approval
signature. For initial release, repeat the current eligibility checks after
the network exchange. Resolve evidence under the original lock, verify the
owner record and the witness again and preserve the original receipt ID.

| Owner | Recovery boundary |
| --- | --- |
| SSH | Consume the proof once. Reserve all serials before signing. Withhold every hop if any step fails. A pending enrollment cannot support issuance. Reconciliation may confirm the original enrollment, and subsequent issuance requires a fresh proof. A withdrawal denies the exact key immediately. |
| Administrator verifier | Commit approval and its evidence separately from authorization to release a signed decision. Only the original live completion can release it. For a root assessment, verify the previously released switch and original receipt. |
| Retirement | Keep the denial effective. Repeat the same case and fingerprint to resolve the original record. Never select a replacement key for a retry. |
| Target | [Reconcile authorization](../operations/04-identity.md#when-can-a-target-release-a-command-or-confirm-closure) as evidence only. For [termination](../operations/identity-withdrawal.md#end-a-target-session), recheck the same frozen scope and original deadline. Preserve uncertain observations and escalate any remaining active login. |
| OpenXPKI | Preserve the InnoDB certificate, workflow, associations, held leaf, outbox, generation and confirmation together. A [receipt retry](../operations/03-cryptography/certificate-authority.md#how-do-i-resolve-a-pending-issuer-receipt) cannot call the signer. Recheck current issuance status before release. Continue permanent revocation through the CRL transaction independently. |
| External owner | Require the same atomic commit, exact original, live reply and coverage of direct writes before admitting that integration. Continue revocation, credential removal and session containment during an outage. A separate observer cannot reconstruct a missing owner transaction. |

Follow [pending operation recovery](../operations/06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt).
Reconcile any unconfirmed delivery independently, including KRL or CRL handling
where applicable. A verified receipt alone cannot establish listener acceptance,
command execution or denial within the withdrawal SLA.

## Acceptance and recovery

The [coverage fixture](../../tests/fixtures/SensitiveOperationProbe.sysml) checks the selected
Trust and Identity operation sets and exercises missing or mismatched routes,
reconciliation and denial. The [receipt fixture](../../tests/fixtures/IndependentReceiptProbe.sysml) exercises
placement, membership, terminal correlation and acknowledgment. The
[interoperability test](../../tests/test_audit_receipt.py) uses the broker, issuer
worker and receipt API with ephemeral loopback TLS, disposable state evidence
and simulated store peers. The [issuer checks](verification.md#control-audit-receipt-predicate)
follow the same pending event through a logical backup and clean database import.
The [role checks](../../tests/test_audit_receipt_role.py) exercise the local review path.
These checks leave actual replicated storage, failure behavior and owner acceptance open.

Before allowing success, each Trust or Identity owner must demonstrate durable owner state,
fencing and a recoverable outbox. The Protected Logging owner must verify independent
access, disk flushes, actual host separation, capacity, quorum and continued writes
after each single host loss. Check the original before and after restart and restore,
including a lost response and an exact retry. Retain the versions, witnesses, ordering
and observed outcomes. Restore lost members and requalify both sides within the
applicable SLA before further planned work. A second concurrent loss is outside this
selection. Validate separately that operators can keep a credential disabled, explain
a pending result and recover the same case without repeating a change.
