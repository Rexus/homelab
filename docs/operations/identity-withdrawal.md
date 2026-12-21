# Withdraw access and verify closure

Start from [Identity operations](04-identity.md#how-is-withdrawal-verified-within-the-sla).
The Identity owner coordinates the case. Each owner must stop new access and
check what the person or device can still do through existing sessions.
Follow [NIST SP 800-63B-4 on authenticator events](https://pages.nist.gov/800-63-4/sp800-63b/events/)
for loss reporting, invalidation and recovery notifications. The
[session guidance](https://pages.nist.gov/800-63-4/sp800-63b/session/) explains
why each application must check its own sessions after identity provider logout.
The withdrawal deadlines come from the applicable owner agreements.

## Record the decision and contain access

1. Record the authorized case ID, decision time in UTC, reason, reviewer,
   immutable subjects, affected devices, credentials, permissions and owners.
   Derive each deadline from the approved SLA and the original decision time.
   Keep that time across retries. Escalate missing owners or deadlines immediately.
2. Verify an independent administrator and recovery route. Preserve the current
   admission records and protected audit trail. Freeze new access in scope now.
   If a verifier is unavailable, isolate the exposed route through its owner and
   leave the result open. Never restore password fallback or direct root login.
3. Assign the applicable actions below in parallel. Use protected operator
   accounts, reviewed code and private inputs outside Git. Keep tokens, assertions,
   PINs, raw session records and key material out of reports.

| Reason | What to withdraw |
| --- | --- |
| Lost YubiKey | Trace the physical key to every [workstation](#suspend-workstation-sign-in), [Keycloak registration](#withdraw-keycloak-access) and [administrator registration](#retire-an-administrator-registration). Stop affected sessions. Check the independent spare before replacement. |
| Lost workstation | Block the device, [withdraw its SSH key](04-identity.md#how-is-an-ssh-workstation-withdrawn) in every audience and close its web, relay and target sessions. Keep an unreachable workstation open for investigation. |
| Permission change | Remove the exact grant from its owner and deployed copies. Mirror target scope changes at the broker. [End affected sessions](#end-a-target-session) and test continued ordinary access. Keep unrelated registrations. |
| Departure | Follow [directory and consumer revocation](04-identity.md#revoke-access) for both identities. Remove all assigned routes, registrations, delegated rights and retained sessions. Preserve identity history. |
| Authority outage | Suspend dependent approvals, invalidate pending decisions and use [independent recovery](04-identity.md#what-if-an-administrator-grant-or-verifier-is-withdrawn). Reconcile counters, withdrawals and issued credentials before reopening. |

For SSH, follow [issuer withdrawal](../deployment/stage-05-identity/procedures/ssh-issuer.md#4-withdraw-and-verify)
and verify the [key revocation list at each listener](../development/passwordless-ssh.md#check-a-withdrawn-ssh-route).
Test both certificate renewal and reuse. Check each jump, tunnel and destination
separately. For applications, revoke tokens, sessions and cached permissions at
the consumer, including [Kubernetes bindings](../deployment/stage-05-identity/procedures/kubernetes-cli-access.md#3-register-the-client-and-namespace-access).

## Confirm withdrawal receipts

[![The workstation and realm each preserve a withdrawal before independent confirmation](../../architecture/generated/control-services/WithdrawalReceipts.svg)](../../architecture/generated/control-services/WithdrawalReceipts.svg)

*Figure: The realm records each changed object in PostgreSQL. The workstation
switches both login services to one reduced mapping. Each owner submits its
original event to the independent receipt authority.*
In SkyView, open [IdentityProductArchitecture.sysml](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | Withdrawal receipts**.

Check the [selected owners and independent witness](../engineering/audit-receipts.md#prepare-the-withdrawal-writers)
before relying on either path. Contain access first. An absent reply can mean
the change already took effect. Preserve the active denial, original inputs,
event and case deadline. Use the read-only descriptions below to identify
outstanding effects. Reconcile only those original receipts. If an effect
never committed, keep it open and obtain fresh approval for the remaining work.
Escalate any missed SLA or unavailable writer to the Identity owner.

Recheck existing sessions, spared credentials, offline access and each consumer
separately. Track receipt confirmation and the SLA verdict separately.

## Suspend workstation sign-in

On each reachable workstation, use supervised local root privileges through
the independent console. The [mapping tool](../../shared/ansible/roles/workstation_fido2/files/withdraw_mapping.py)
removes the affected UID's **entire pair** from a candidate. If no other
mapped UID remains, isolate the workstation and follow supervised replacement.
The tool refuses an empty roster.

From the reviewed Shared `ansible/roles/workstation_fido2/files` directory in
Bash, set `active_sha` to the approved digest used by both `login` and
`gdm-password`. Replace the example FQDN, removed UID and remaining UIDs
with the current roster in its original order.

```bash
mapping=(--host client.example.test --uid samplea --approved-sha256 "${active_sha:?}" --retain sampleb samplec)
/usr/bin/python3 -ISB withdraw_mapping.py "${mapping[@]}"
```

Check `Review only` and record `reviewed_sha256` as `candidate_sha`. Set the
[workstation play](../deployment/stage-05-identity/procedures/workstation-fido2.md#review-the-workstation)
to the retained UIDs in that order. Run its `stage` phase to prepare the
isolated test service. For this reduced roster, use the following command
in the same local shell in place of new enrollment.

```bash
/usr/bin/python3 -ISB withdraw_mapping.py "${mapping[@]}" --stage "${candidate_sha:?}"
```

Require `Staged` and the same digest. This leaves live login unchanged.
Test both keys per retained person and refusal of the removed UID. For a
workstation enrolled with receipts, keep its original `workstation_fido2.audit`
through staging and activation. At activation set `reviewed_sha256` to the
candidate digest and add `withdraw` with `uid` and `approved_sha256` set to the
removed person and **previous active** digest. Then
[approve activation and recheck both services](../deployment/stage-05-identity/procedures/workstation-fido2.md#activate-and-recover).
End existing desktop sessions separately. Require a newly approved pair before
restoring the affected person's local access. On an audited workstation,
replacement requires a separately reviewed enrollment transition.

If activation is uncertain, check both PAM routes against `current/mapping`
under `/etc/homelab-fido2`. From the supervised console, inspect the latest
withdrawal, then supply the original `operationIdentity` as `operation_id`.
For an older case find it in the retained `generations/*/record.json` and
pass `--operation-id` to `describe` too.

```bash
owner=/usr/local/libexec/homelab/workstation_fido2/mapping_receipt.py
/usr/bin/python3 -IB "$owner" describe
/usr/bin/python3 -IB "$owner" reconcile --operation-id "${operation_id:?}"
```

Require the matching receipt under `receipts/` and verify the removed UID
remains denied across both services. Reconciliation checks the active chain
without switching the roster back. Never restore an older generation to retry.

## Withdraw Keycloak access

On the Tier 0 controller use the [Keycloak tool](../../tier-0/ansible/roles/identity_withdrawal/files/keycloak_withdrawal.py)
under the authorized operator's identity. Serialize changes. Set `kc_home` to
an absolute private directory, mode `0700`, with three operator-owned files
mode `0600`. Supply the Keycloak approval expiry in integer UTC epoch seconds.

| File | Inputs |
| --- | --- |
| `ca.pem` | Approved TLS trust bundle for the issuer |
| `authority.json` | Exact HTTPS `issuer` including `/realms/platform` for the example. Copy `keycloak_passwordless_federation_id` and `keycloak_passwordless_users` from the [verified enrollment](../deployment/stage-05-identity/procedures/keycloak-passwordless.md). Each user has `uid`, `id`, `primary` and `spare`. |
| `withdrawal.json` | `case_id`, `issuer`, ordinary `uid`, immutable `subject`, `credential_id`, `session_ids`, Boolean `departure` and approval expiry `expires`. |

For the [audited realm](../engineering/audit-receipts.md#prepare-the-withdrawal-writers)
add `audit` to `authority.json` and an explicit Boolean `disable_user` to
`withdrawal.json`. Disablement requires approved departure and a complete
online session selection. The tool removes the selected credential first,
ends selected sessions and finally disables the account when requested.

Select one enrolled passwordless registration by its Keycloak record ID or
use `null` for session-only action. List exact affected online session IDs.
Select at least one registration, session or approved disablement. Set `departure` to `false` for
scoped removal. Only for approved departure, block new logins first, set it
to `true` and list **all** current online sessions for that subject.
Departure with sessions invokes user-wide logout. It can affect a sign-in
that races the review. Keep new entry blocked through reconciliation.
Repeat the review for each additional affected registration.

From Tier 0 `ansible/roles/identity_withdrawal/files`, arrange a fresh protected
stream with a short-lived authorized admin token on descriptor 3 for each call.

```bash
python3 -I -B keycloak_withdrawal.py --home "${kc_home:?}" <&3
```

Compare the `reviewed` case, selections and live inventory with the approved
scope. Set `review_sha` to that response's `review_sha256` only after review.

```bash
python3 -I -B keycloak_withdrawal.py --home "${kc_home:?}" --apply "${review_sha:?}" <&3
```

Require `verified` with the same digest. For audited withdrawals require
one matching receipt per removed credential, terminated online session
and disabled user in `effects`. A result with `receipt_status=unselected`
covers only legacy readback. The tool reads back credentials and
online sessions after each [Keycloak Admin API](https://www.keycloak.org/docs-api/latest/rest-api/index.html)
change. For a pending or ambiguous audited attempt, preserve the three files
byte for byte and use the original review digest. Describe requires no token.
Obtain [independent attribution](../engineering/audit-receipts.md#prepare-the-withdrawal-writers)
for each effect before reconciling with a fresh token on descriptor 3.

```bash
python3 -IB keycloak_withdrawal.py --home "${kc_home:?}" --describe "${review_sha:?}"
python3 -IB keycloak_withdrawal.py --home "${kc_home:?}" --reconcile "${review_sha:?}" <&3
```

Reconciliation can confirm committed effects after approval expiry without
repeating the API change. Require `reconciled` with the original identities.
A missing effect or expired witness keeps the case open. Preserve partial
results and review a new selection only for work that still needs doing.
Check the spared registration and unaffected sessions. Verify offline access,
issued tokens and consumer logout independently.

## Retire an administrator registration

The [independent receipt decision](06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt)
applies separately at each selected writer. A withdrawal SLA verdict measures
observed denial and closure. It cannot substitute for an individual receipt from
the realm, workstation, issuer, broker or target.

Before removing the registration from the protected policy, compare the account
pair, both immutable IDs and the selected slot with independent enrollment records.
Use the [broker shell and directory](../deployment/stage-05-identity/procedures/administrator-elevation.md#4-exercise-one-decision)
for each affected authority. Set `case_id` to the approved case and
`credential_sha256` to the lowercase SHA-256 hex digest of the administrator
credential ID's unpadded base64url text, ASCII without a newline. Replace
the example identities and slot. The command retires the registration immediately.

```bash
broker retire --admin samplea_adm --subject person-1 --admin-subject operator-1 \
  --slot primary --credential-sha256 "${credential_sha256:?}" --case-id "${case_id:?}"
```

For an [audit-required broker](../engineering/audit-receipts.md), exit 2 with
`pending` on stderr means the retirement committed and confirmation is outstanding.
Save the three correlation identities privately. [Reconcile that same case](06-resilience/protected-logging.md#how-is-an-audit-required-retirement-reconciled)
while continuing to contain access. A lost connection also needs reconciliation.
The local-only profile supplies no independent acknowledgment.

Check `retired`, the case, fingerprint and `retired_at`. Verify pending and
fresh approvals using this key fail. Check the unaffected spare independently.
Preserve the broker database and reconcile retirements on restore. Invalidate
already delivered approvals and active processes at the target.

## End a target session

On each affected EL10 target use independently authorized privileges from
a different tracked session. Do not sign in as root. Require synchronized
clocks, host PID and mount namespaces, a readable unified cgroup hierarchy
and logind with JSON session listing. Prevent concurrent reassignment of the
login during review and termination. Logind cannot atomically compare the
reviewed identity and terminate it. Keep
the protected [admission record](../deployment/stage-05-identity/procedures/administrator-elevation.md#3-bind-the-target-active-session-and-broker)
`session-<sid>.json` even after certificate expiry. Set `target_home` to
the protected target state directory and `sid` to the decimal audit session ID.
Have an independent reviewer authorize `termination-<sid>.json` in the same
directory, mode `0600` and owned by root, with exactly these fields.

| Fields | Source |
| --- | --- |
| `case`, `reviewer`, `approved` | Withdrawal case ID, independent reviewer ID and explicit Boolean `true` |
| `login`, `subject`, `target`, `boot`, `session` | Ordinary account, immutable ID, target, boot UUID and audit session string from the admission |
| `uid`, `logind`, `leader`, `start_ticks` | Numeric Linux UID, logind session ID string, numeric leader PID and field 22 of its current `/proc/<pid>/stat`. Correlate with the live remote SSH login and audit records. |
| `issued`, `expires`, `deadline` | Integer UTC epoch seconds. The authorization interval is at most 300 seconds. A new authorization never moves the original SLA deadline. |

Use the protected target directory `/usr/local/libexec/homelab` containing
[terminate_session.py](../../shared/ansible/roles/host_elevation/files/terminate_session.py)
and the [reviewed target modules](../deployment/stage-05-identity/procedures/administrator-elevation.md#1-prepare-the-candidates).
Use the same state directory as the elevation gate. Check the selected
[target audit profile](../engineering/audit-receipts.md#prepare-an-enforcing-target)
and review one session.

```bash
terminate() { /usr/bin/python3 -ISB /usr/local/libexec/homelab/terminate_session.py --home "${target_home:?}" --session "${sid:?}" "$@"; }
terminate
```

Compare `reviewed`, case, audit and logind IDs. Only after approval set
`approval` to the returned `approval` digest. This action cancels permits
and switched state before requesting termination of the selected login.

```bash
terminate --approve "${approval:?}"
```

Recheck removal without sending another termination request.

```bash
terminate --check-closed
```

The host reserves the exact scope before asking [logind to end the session](https://man7.org/linux/man-pages/man1/loginctl.1.html).
If the response is lost, keep denial in place. Never resend a reserved action
or broaden it to the whole UID. If a surviving process or an uncertain reservation
requires further intervention, escalate to the target owner under the original SLA.

For an audited target, require `closed` and `receipt_status=verified`. Match the
operation, event, content and receipt identities to the original case. Record
`observed` from the first committed absence, `timing` against the original deadline
and `checked` from the latest absence check. Preserve late results. A local
`receipt_status=unselected` cannot qualify an audited target.

On `stale` or `unconfirmed`, keep the route contained. Investigate the login,
scope and processes. If a terminal exists, [recover its correlation fields](04-identity.md#when-can-a-target-release-a-command-or-confirm-closure)
for the reviewer. After fresh evidence is available, repeat **only** `--check-closed`.
Renew only `issued` and `expires` for a follow-up check. Preserve the boot, session,
scope, case and deadline. Receipt recovery rechecks absence before confirmation.
If the first observation never committed, use the next verified observation and
leave earlier timing unproven. Check remaining tunnels,
consumer sessions and unaffected access, then [assess the evidence](#assess-the-evidence).

## Assess the evidence

The Identity owner keeps two private JSON records. Use opaque IDs and
references to protected evidence. Keep both records and the assessment in
the case history. Authenticate owner reports independently. A matching
digest detects a different plan but cannot authenticate a reporter.

From the Homelab source root, print a complete synthetic example with the
[test fixture](../../tests/test_identity_withdrawal.py). Its two paths and
short deadlines are only for testing.

```bash
python3 -B tests/test_identity_withdrawal.py --example
```

### Prepare the approved plan

* Record `case`, immutable `subject`, `permission`, `reason`, `inventoryRef`,
  `decisionAt`, `approved` and the approved maximum observation age in
  `maxAgeSeconds`. Use ISO 8601 with an explicit UTC offset for assessment
  timestamps. Convert operator tool epoch outputs before entering them.
  Reasons are `keyLoss`, `deviceLoss`, `grantWithdrawal`, `departure` and
  `authorityLoss`.
* Build `paths` independently from the entitlement, registration, issuance
  and active session inventories. Give each enforcement point a distinct ID.
  Cover `directory`, `local`, `federation`, `issuer`, `listener`, `elevation`
  and `consumer`. For each absent domain give the reviewed reason and
  supporting reference in `excluded`. An unreachable owner stays in scope.
* Each path records `domain`, `authority`, `owner`, SLA `revision`, `approved`,
  nonnegative `limitSeconds`, `priorMiss`, and the exact `credentials` and
  `sessions` ID lists. Include pending approvals, cached decisions, offline
  tokens and application sessions where applicable. Use empty lists only
  after confirming absence. A lost key needs at least one identified
  credential. Reconcile any concurrent grants and preserve
  original decision times and previous misses when revising the inventory.
* For loss, supply one `restorations` entry per affected service with
  `scenario` equal to the withdrawal reason. Use the
  [shared restoration contract](../../shared/scripts/check_restoration.py)
  with its owner, procedure, two probes, two limits and SLA revision. Bind
  `startEventIdentity` and `startedAt` to the actual qualifying event.
  A loss report can start recovery before the withdrawal decision.
  Use an empty object for a planned removal without a recovery obligation.

### Collect the latest evidence

Bind the second file to `case`, `subject`, `permission` and `planSha256`
over the exact approved file bytes. Match each path ID, `owner`, `authority`
and `revision`. Require the latest `observedAt` and an `evidenceRef` covering
each effect. Never substitute an earlier success for a newer failure.

1. Establish `grantRemoved` at the owner and `freshDenied` at the actual
   decision point. Check each old ID in `credentialsDenied` and
   `sessionsClosed` using the same scope as the plan. A timeout, an expired
   credential or a successful request to log out cannot prove termination.
2. Record `verifiedAt` as the first time **all** required effects had been
   confirmed, using the last of those confirmations. Set `stillOutstanding`
   to false only for confirmed closure. Use true for observed continuing
   access and null for an unknown result. Withhold a confirmation time for
   an incomplete path. Keep a proven miss in the protected history.
3. After the last affected closure, under `controls` record `observedAt`, `evidenceRef` and
   `unrelatedAccessVerified`. For a selective change require
   `selectedAccessPreserved` and verify `allPersonalAccessRemoved` is false.
   For departure verify `allPersonalAccessRemoved` is true and
   `selectedAccessPreserved` is false. Use another authorized person as
   the positive control.
4. Match each `restorations` incident to its own plan. Retain the original
   event, times, probe references, current results and prior misses. In
   `checks` require independent authorization, replacement sign-in, a
   separately enrolled and independently held spare and denial of old access.
   For an authority outage verify independent direct and normal access to
   the original authority during the outage, then federation and protection
   after repair. Test the replacement without relying on the lost factor.
   Protection cannot precede service return or the last affected closure.

### Read the result

On the protected controller set `plan` and `evidence` to absolute private
paths. From the Shared repository root run the
[read-only assessment](../../shared/scripts/check_identity_withdrawal.py).

```bash
python3 -ISB scripts/check_identity_withdrawal.py --plan "${plan:?}" --evidence "${evidence:?}"
```

The [Tier 0 play](../../tier-0/ansible/playbooks/deployment/identity-withdrawal.yml)
runs the same check locally. From its repository root with Shared alongside,
use a protected variables file containing only `identity_withdrawal_plan`
and `identity_withdrawal_evidence` set to those absolute paths.

```bash
CONTROL_NODE_COLLECTIONS_MODE=check ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/identity-withdrawal.yml -e "@${private_paths:?}"
```

Each owner deadline is inclusive. Check `caseMatched` and `coverageVerified`
first. Review `observedClosed` separately from
`withdrawalVerdict`, `serviceVerdict` and `protectionVerdict`. Missing or
stale proof leaves acceptance open. Confirmed continued access past a deadline
or a late closure is a miss. Escalate either result immediately to the owner
and keep containment until rechecked. Only a complete `met` report exits zero.
Neither command performs withdrawal. Preserve the private report, notify
the affected person through an independent channel and record the service
owner's acceptance or refusal separately.
