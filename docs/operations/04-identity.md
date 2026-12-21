# Identity and access operations

The operating scope is the accepted directory pair, sign-in service and its database. Application
authorization and independently held recovery material remain separate responsibilities.

The [Identity Reference Deployment view](../../architecture/generated/control-services/IdentityReferenceDeployment.svg) shows the selected sign-in,
LDAPS and database connections. The [Offline Certificate Authority view](../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)
shows the separately controlled CA custody boundary. This operating map combines them with backup
and recovery placement.

![Identity services with IdP storage below Keycloak and offline custody at the bottom](../reference/diagrams/identity-operations.svg)

*Figure: The completed reference keeps the sign-in runtime to the left of its directory dependency.
The IdP and database counts are the supplied defaults, not physical-host or failover guarantees.
Independent recovery copies are a custody requirement outside the connected runtimes.*
The dotted Identity services box is a functional grouping. Kubernetes uses `control_cluster`, with the
IdP and its database in the `keycloak` namespace; FreeIPA uses the separate `identity` network.
The incoming-rule annotation is outside Tier 0 and points directly to Traefik ingress.
Keycloak tries `idm-1`, then `idm-2` using the ordered `control_applications_ldap_url` value.
The dashed LDAPS path shows connection failover to the replica.
Offline recovery custody sits at the bottom, outside connected runtimes.
[Editable figure](../reference/diagrams/identity-operations.svg).
[Stage 5 deployment](../deployment/stage-05-identity/README.md#figure-identity-federation),
[runtime inputs](../../tier-0/ansible/group_vars/control_applications.yml.example) and
[replica defaults](../../tier-0/ansible/roles/control_applications/defaults/main.yml)
own the selected realization; the [recovery set](06-resilience/backups/recovery-set.md) owns independent copies.

<details>
<summary>SkyView design view</summary>

[![Keycloak, PostgreSQL and the separate FreeIPA directory members](../../architecture/generated/control-services/IdentityReferenceDeployment.svg)](../../architecture/generated/control-services/IdentityReferenceDeployment.svg)

*Figure: Keycloak uses the primary directory connection and its configured fallback. Its Kubernetes database and the dedicated directory members have separate runtime boundaries.*
In SkyView, open [IdentityProductArchitecture.sysml](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity Reference Deployment**.

</details>


Use existing client networks, identity groups and application permissions. Tier ownership is
not a user role, a Wi-Fi network or an automatic authorization grant. The
[network design](../reference/capabilities/05-networking/README.md),
[identity design](../reference/capabilities/09-identity/README.md) and
[service SSO gate](../deployment/stage-05-identity/procedures/service-sso.md) own those contracts.

**Install:** [Stage 5: Identity](../deployment/stage-05-identity/README.md).
**Configuration:** retain the owning tier's accepted directory/federation inputs from that
procedure; application roles and gateway policy remain with their respective owners.
For service loss, use [directory recovery](06-resilience/recovery/freeipa-ca.md) or
[Keycloak recovery](06-resilience/recovery/keycloak.md).

In **`<prefix>-tier-0/`**, the principal configuration locations are:

| Scope | Configuration and workflow |
| --- | --- |
| FreeIPA hosts and directory | `ansible/group_vars/foundation.yml`, inventory and original foundation state; [directory procedure](../deployment/stage-05-identity/procedures/freeipa.md) |
| Keycloak federation and service clients | `ansible/group_vars/control_applications.yml` and its protected credential inputs; [identity-provider procedure](../deployment/stage-05-identity/procedures/keycloak.md) |
| Human Kubernetes CLI and namespace access | `ansible/group_vars/kubernetes_human_access.yml`; [client/RBAC reconciliation](../deployment/stage-05-identity/procedures/kubernetes-cli-access.md) |

<a id="contents"></a>

## Find a task

- [How is a family, guest or IoT device connected?](#household-devices)
- [Which permissions belong to each role?](#team-roles)
- [How is a person granted application access?](#join-and-leave)
- [How is a departing person's access revoked?](#revoke-access)
- [How is withdrawal verified within the SLA?](#how-is-withdrawal-verified-within-the-sla)
- [How is remote administration enabled?](#remote-administration)
- [How does directory failover work?](#how-does-directory-failover-work)

## How does directory failover work?

1. In **`<prefix>-tier-0/ansible/group_vars/control_applications.yml`**, list both replicated members
   in `control_applications_ldap_url`, separated by spaces. Each URL uses its member's TLS name.

   ```yaml
   control_applications_ldap_url: >-
     ldaps://idm-1.lab.example.com:636
     ldaps://idm-2.lab.example.com:636
   ```

2. Select the existing Keycloak service explicitly for this federation update. Retain its accepted
   database/backup phase and private inputs. Run from **`<prefix>-tier-0/`** using the execution host.

   ```bash
   ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, ansible/playbooks/deployment/control-applications.yml -e @ansible/group_vars/control_applications_secrets.yml --ask-vault-pass -e '{"control_applications_components":["keycloak"]}' -e control_applications_action=apply
   ```

   For an existing external Secret owner, replace the private-file argument with its encrypted
   controller override containing `control_applications_ldap_bind_password` and
   `control_applications_keycloak_auth`. Retain `control_applications_manage_secrets: false`.
   Later installation stages may have left another product selected in the shared input file.

3. During a planned test, make `idm-1` unreachable from Keycloak and verify a real application login
   through `idm-2`. Restore `idm-1` and verify replication and login again. Include both refused
   connections and a silently dropped connection in the selected release's acceptance test.

Keycloak tries the URLs when opening a connection. An interrupted operation can need a retry.
The default connection timeout is five seconds per unavailable member. Optional settings live in
`ansible/roles/control_applications/defaults/main.yml`. [2]

<a id="household-devices"></a>

## How is a family, guest or IoT device connected?

**Work on:** the UniFi Network administration interface, then an ordinary test client.
**Prerequisites:** approved VLAN/zone plan and independent router/DHCP/DNS/time services.

1. Place ordinary workstations, family devices, guests and IoT equipment in explicitly selected
   Tier 2 client networks. Map the actual VLANs/ports/SSIDs to zones through the
   [UniFi procedure](../deployment/foundation/network/unifi.md).
2. Permit DNS/time and selected application endpoints. Deny hypervisor/BMC, directory
   administration, storage administration, original logs and cluster-control access.
   Scope printer/discovery exceptions to the required client/device groups, not every VLAN.
3. Test the ordinary experience while Kubernetes, FreeIPA, Keycloak and Tier 1 are unavailable.
   Router/DHCP/bootstrap DNS/time and ordinary Internet access must not need those later services.
   Applications requiring SSO can be unavailable during an IdP outage; record this explicitly.

Keep browser/application access separate from infrastructure access. A family account or
developer laptop does not become a privileged workstation by joining the same identity directory.
Existing gateway, DHCP/DNS and Wi-Fi configuration remains operator-owned; this kit does not install
a household router or automatically configure every appliance.

**Expected:** selected applications and ordinary Internet use work; management APIs remain denied.
**Stop/rollback:** if a client reaches Control or loses required basic connectivity, undo the
last reviewed port/SSID/network assignment or rule through the gateway's independent admin path.

<a id="team-roles"></a>

## Which permissions belong to each role?

Record exact group names and actual permissions in project administration. The following is a
starting responsibility matrix, not a supplied cross-product role synchronizer:

| Role | Permitted scope | Excluded authority |
| --- | --- | --- |
| Infrastructure administrator | Explicit Tier 0 administration and audited recovery duties | Offline root/key custody unless separately authorized |
| Platform operator | Selected Tier 1 delivery/diagnostics and service administration | Tier 0 credentials and original-log mutation |
| Developer | Selected source projects, job results, lab namespaces and application-log views | Shared infrastructure provisioning, other teams' Secrets or raw security archives |
| Employee/family member | Selected applications through their normal authentication interface | CI, cluster administration and management networks |
| Guest/IoT device | Explicit network/application exceptions | Default east-west, identity administration or Control access |
| Recovery/log custodian | Separately approved restore or evidence-reading duties | Routine developer authority does not imply this role |

The direct infrastructure-CI exception changes this matrix: administrators of the trusted
GitLab project and its control/hosting plane are Tier 0 authorities. Record that accepted
[trust decision](../deployment/stage-09-development/procedures/infrastructure-runner.md#step-1-accept-direct-ci-trust)
instead of describing that project as ordinary Tier 1 application automation.

<a id="join-and-leave"></a>

## How is a person granted application access?

**Work on:** the authorized directory, IdP and each application's administration interface.
**Prerequisites:** an approved role/scope, accepted SSO and independently retained recovery access.

1. Enroll the account in the directory using its native administration interface. Assign only
   reviewed groups. Configure each application's group/role mapping; a successful OIDC login
   alone grants no permission. Verify one permitted action and an unrelated denied action.
2. For developers, bind only the intended source project, namespace, runner and
   [approved log scope](../deployment/stage-08-observability/step-14b-protected-log-search.md).
   Keep shared administrative accounts and credentials out of routine work.
3. Test a new login, the intended operation and another team's denied operation; record exact
   group/role mappings and the service-specific revocation procedure in project administration.

**Expected:** only the approved application/project/log view is available. An OIDC login
does not grant cluster, CI or infrastructure administration.
**Stop/rollback:** remove the newly granted memberships/roles if scope tests fail; preserve audit records.

<a id="revoke-access"></a>

## How is a departing person's access revoked?

Start the [withdrawal record](identity-withdrawal.md) before disabling either account.
Keep the approved decision time even if a product owner has to retry. Include the
ordinary account, any paired administrator and any independent routes.

**Work on:** an authorized FreeIPA administrative session and each affected product.
**Prerequisites:** verified account identity, a revocation record and another working recovery administrator.

1. Identify the directory account before changing it:

   Run on **the authorized directory administration host with the approved operator identity**.

   ```bash
   read -r -p "Approved account to disable: " IPA_ACCOUNT
   ipa user-show "$IPA_ACCOUNT"
   ```

2. After verifying the person/scope, disable the account without deleting its identity history: [1]

   Run on **the authorized directory administration host with the approved operator identity**.

   ```bash
   ipa user-disable "$IPA_ACCOUNT"
   ipa user-show "$IPA_ACCOUNT"
   ```

3. Remove retired memberships and product permissions. Revoke IdP/application sessions,
   refresh tokens, personal/service tokens, SSH keys and VPN/device access at their owners.
   Rotate shared secrets if exposure is possible.
   For Kubernetes, review existing namespace RoleBindings explicitly: removing a namespace from
   the human-access inputs does not prune its old binding. Follow the
   [CLI/RBAC ownership contract](../deployment/stage-05-identity/procedures/kubernetes-cli-access.md#3-register-the-client-and-namespace-access).
4. Test an existing session, an existing API token and a fresh login. Record any accepted
   revocation delay; preserve identity and audit records under the retention policy.

Directory disablement does not itself revoke every application session, API token, cached group
mapping or SSH key. Record the product-specific revocation path and accepted delay in the
service's local runbook. Preserve identity/audit records according to retention policy.

**Stop:** do not disable the only working recovery administrator. If the wrong identity was
changed, use independently authorized recovery to correct it; restoring directory access does
not recreate revoked product tokens. No cross-product revocation playbook is supplied.

## How is passwordless access accepted?

Follow the [Stage 5 ceremony](../deployment/stage-05-identity/README.md#20a-enroll-the-ordinary-user-and-both-keys).
For each person, retain the approved directory identity, workstation, issuer, selected
client, policy revision, decision, observation time and recovery owner in the private
change record. Correlate public references without logging PINs or authentication data.
After binding or replacing a key, notify the person through a previously verified
independent channel. Identify the affected account and how to report an unexpected
registration. Follow the [authenticator lifecycle guidance](https://pages.nist.gov/800-63-4/sp800-63b/events/)
for withdrawal and recovery. The plays leave notification to the identity owner.

| Boundary | Required evidence before handover |
| --- | --- |
| [Workstation](../deployment/stage-05-identity/procedures/workstation-fido2.md) | Check the selected mapping digest and both local service stacks. Prove PIN and presence with the primary and spare separately at console login, graphical login and unlock. Refuse an absent, unbound or wrong key and any password fallback. |
| [Web sign-in](../deployment/stage-05-identity/procedures/keycloak-passwordless.md) | Verify both supervised registrations against the same directory person. Read back the client override and realm policy. Test each key from a fresh browser session, refusal of weaker methods, the consumer's ordinary-only decision and withdrawal of existing access. |
| Independent recovery | Prove two physical devices under separate custody, a working independent administrator route and the approved rollback. Confirm the operator can still restore access if either verifier is unavailable. |

Use [the enrollment case](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml)
for the technical verdict. Ask the operator and owner separately whether the prompts,
workstation behavior, recovery time and custody arrangements are acceptable.
Treat a changed mapping, role, client, issuer, enrollment policy or service stack
as a reason to repeat the affected checks. On loss, withdraw the affected registration
at **both** verifiers, close sessions and follow the approved restoration SLA.
Replace the entire local roster with the reviewed selection and requalify the spare.

## How does an operator reach a managed host?

[![Enrolled ordinary access goes directly to Lab and through separate Services and Control relays](../../architecture/generated/control-services/HostAdministration.svg)](../../architecture/generated/control-services/HostAdministration.svg)

*Figure: One managed target type serves all three tiers. The expanded Control example shows where the host checks the ordinary SSH identity, paired administrator switch, exact command and separate shell permission. Each target uses the same approval contract.*
In SkyView, open [IdentityProductArchitecture.sysml](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | SSH routes and target privileges**.

Use this route only after [the passwordless profile](../reference/capabilities/09-identity/02-passwordless-access.md)
has been commissioned. The [offline renderer](../development/passwordless-ssh.md)
cannot establish that a site is ready. This internal path needs no Internet-facing listener.

1. On the enrolled workstation, verify the intended person, tier and target.
   [Obtain the ordinary certificate](../deployment/stage-05-identity/procedures/ssh-issuer.md#3-prove-the-device-and-request-access)
   for that target and, when needed, its own tier's jump certificate.
   Verify each host key. Stop on any unexpected host or approval prompt.
2. Connect as the ordinary user directly to Tier 2 or through the approved destination-tier
   relay to Tier 1 or Tier 0. Check the actual target and current identity before switching.
   A relay grants no shell. Never forward a key agent or send a PIN to the target.
3. Proceed only after the [target elevation checks](../deployment/stage-05-identity/procedures/administrator-elevation.md)
   have passed on this host. Confirm the ordinary UID, paired account, host, tier,
   session and requested switch on the workstation. Use the separate administrator
   credential. As `sam`, use `su - sam_adm` for the approved switch. Verify the
   effective identity. Stop on an unexpected prompt, missing pair or password request.
4. Request one permitted diagnostic for this session. Check the complete command and
   arguments, then run `sudo -n /usr/local/libexec/homelab/linux_elevation.py` without
   arguments. Each invocation needs a new permit. A timeout or failed execution
   requires another decision. The separate root-shell assessment cannot launch a shell.
5. Exit the paired account, verify return to the ordinary identity and close the
   connection. Correlate admission, switch, permit, execution result, refusals and
   closure in protected logs. An approval alone cannot establish successful execution.

For key loss, suspend all affected bindings on that key. For device loss, withdraw
its enrollment and certificates. Close sessions and tunnels, verify fresh and
retained denial, then restore with independent authorization and a separately enrolled
spare under the agreed SLA. [Review the evidence](../engineering/privileged-access-checks.md)
without recording secrets. A broker outage must never reopen password login.

## Where is the protected original for an access decision?

Start with the system that made the decision. Record the expected outcomes privately,
including refusals and incomplete attempts. Follow each one to its actual host or pod
at the time of the decision, then to the approved stream on `log-1`.

[![Workstation, broker, controller and target journals and the Keycloak pod collector reach the same protected receiver](../../architecture/generated/control-services/IdentityProtectedEvidence.svg)](../../architecture/generated/control-services/IdentityProtectedEvidence.svg)

*Figure: Host services on the same OS share its journal reader. Keycloak uses the collector on the node running the pod. Dashed lines point to dependencies, including the input each reader needs. Repeat the expanded Control target for each selected tier.*
In SkyView, open [IdentityProductArchitecture.sysml](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | Protected access evidence**.

| Decision to check | Source and limit of that evidence |
| --- | --- |
| Register or withdraw the personal or spare key | The workstation records the FIDO2 mapping candidate. Verify activation separately. Use the actual PAM service for both an accepted and a denied login and unlock. |
| Enroll a workstation, issue a short-lived SSH certificate or withdraw it | Match the issuer's challenge and disposition with the private device and grant record. Verify `sshd` admission on the actual destination. |
| Elevate or use a command | Compare the verifier's approval or retirement with the target's acceptance, paired switch and sudo decision. An approval does not establish execution. Keep command arguments out of markers. |
| Authenticate through Keycloak, change a credential or end a session | Compare the realm event with the pod, namespace, container, node and time interval. Repeat after a move. The node's TLS identity alone cannot identify the application. |
| Withdraw access and close sessions | The controller records its Keycloak check. Independently verify the realm result and every affected target, relay and consumer. Compare the observed closure time to the [owner deadline](#how-is-withdrawal-verified-within-the-sla). |

Use the [event correlation check](../engineering/operations-evidence.md#trust-and-identity-event-correlation)
for the approved host markers. Review native PAM, SSH listener and realm records separately.
Require an unambiguous owner match, original message, observed transport identity and time
for each. A missing marker, a changed source or a gap in the receiver history leaves the
affected interval open. Preserve the local records and queue, restore the selected path under
its agreed SLA and reconcile the gap before accepting coverage again.

For certificate lifecycle decisions, follow the [OpenXPKI application stream](../deployment/stage-03-logging/procedures/sources.md#trust-and-identity-sources).
Keep authorization, delivery and any required independent durable receipt as separate verdicts.
For realm and workstation changes, [confirm each committed withdrawal](identity-withdrawal.md#confirm-withdrawal-receipts)
before reporting receipt success. Preserve the active denial across retries.
For SSH and administrator approvals, [resolve a pending receipt](06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt)
at the original owner. Review target authorization, realm changes and session
termination independently. An approval at the broker cannot close those checks.

## When can a target release a command or confirm closure?

[![Target authorization and session closure share one outbox and independent receipt client](../../architecture/generated/control-services/TargetReceipts.svg)](../../architecture/generated/control-services/TargetReceipts.svg)

*Figure: On the Control target, PAM and sudo require a verified receipt before
releasing one decision. The closure verifier freezes access first and checks the
login has ended before recording its result. Both paths use the same protected
session database. The authority sits outside the host.*
In SkyView, open [IdentityProductArchitecture.sysml](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | Target receipts**.

Check the [target profile and state](../engineering/audit-receipts.md#prepare-an-enforcing-target)
on each affected host. Keep commands and administrator access withheld during
an outage. Continue [session containment](identity-withdrawal.md#end-a-target-session)
under the original withdrawal deadline. Record a receipt gap separately.

| What the operator finds | What to do |
| --- | --- |
| Broker approval or a ready switch | Check the local decision on that login. Neither the broker nor the target's request queue proves a switch. |
| `target.authorize` committed, reply missing | Recover the evidence below. A new task needs a fresh decision. Check whether the prior task ran before requesting another one. |
| Released switch or command | Check PAM account and session completion or the actual command result. A local `handoff-failed` record cancels that switch. Retain the authorization and correlate it with the original session and executable. |
| Frozen login or uncertain logind response | Check the [original session](identity-withdrawal.md#end-a-target-session) with `--check-closed`. A generic receipt retry cannot confirm absence. |

Use the protected operator shell on the affected target. Match the private
case, host, boot and login to the owner record before choosing an operation.
Keep operator output and all witness inputs outside ordinary user sessions.

```bash
target_proof() {
  /usr/bin/python3 -ISB /usr/local/libexec/homelab/target_receipt.py "$1" \
    --home "${target_home:?}" "${@:2}"
}
target_proof pending
target_proof describe --operation "${op:?Reviewed operation ID}"
```

Give the five correlation fields to the independent reviewer through the approved
channel. Require [fresh evidence](../engineering/audit-receipts.md#select-the-broker-and-state-evidence)
of the same committed decision and current authority. For **authorization only**,
run `target_proof reconcile --operation "$op"` and compare the returned identities
to the original case. A reconciled decision can close an evidence gap. It cannot
switch accounts, create a new permit or execute a command. An empty pending list
does not prove an operation happened. Investigate missing originals and restore
the evidence path under its SLA before accepting coverage.

## How is withdrawal verified within the SLA?

[![Withdrawal coordinator checking the workstation, target, issuer and Keycloak](../../architecture/generated/control-services/IdentityWithdrawal.svg)](../../architecture/generated/control-services/IdentityWithdrawal.svg)

*Figure: The coordinator compares each owner's evidence with the approved scope and deadline. On the Control target, cancelling a permit and ending a running session require separate observations. Repeat this check at every applicable relay, target and consumer.*
In SkyView, open [IdentityProductArchitecture.sysml](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | Withdrawal and session termination**.

Use the [withdrawal and recovery procedure](identity-withdrawal.md) for a lost key,
lost workstation, scoped permission change, departure or authority outage. Test
both fresh and retained access. A missing result stays open. Confirmed late
closure leaves a recorded miss even after access has been restored safely.
Escalate incomplete coverage to the responsible owner before the earliest deadline.

## What if an administrator grant or verifier is withdrawn?

The target owner stops new switches and commands, withdraws the target policy grant
and preserves the protected admission record for correlation. Follow the
[target termination procedure](identity-withdrawal.md#end-a-target-session) to invalidate
permits and terminate the selected session. Verify remaining processes and connections
within the withdrawal window. For a lost
credential the Identity owner also suspends the affected registrations. Verify that
an outstanding approval, a prior switch and a cached sudo decision no longer work.
Check that unrelated ordinary access remains available. A device incident also needs
[workstation withdrawal](#how-is-an-ssh-workstation-withdrawn).

On verifier or state loss, keep elevation closed. Use independent recovery under
the Identity owner's SLA. Reconcile signing pins, credential counters, withdrawals
and consumed decisions against protected records. Invalidate uncertain sessions.
Record service return separately from the target owner's requalification of the
approved and refused paths. Each owner must verify the systems outside the selected host.

## How is an SSH workstation withdrawn?

Identify the ordinary UID, device key fingerprint, issuer audiences, certificate
serials and active sessions. Freeze issuance if any record is uncertain. Use
[issuer withdrawal](../deployment/stage-05-identity/procedures/ssh-issuer.md#4-withdraw-and-verify)
for each audience, including pending approvals. Confirm new requests and replay
are denied. Remove the grants at their source before the next rollout.

Distribute the approved revocation list to every relevant listener. Verify both
the lost key and its issued serials are refused while an unaffected operator can
still enter. Close existing sessions, including relays and multiplexed connections.
Invalidate the affected Keycloak sessions and investigate device compromise.
Certificate expiry cannot close a running shell. Check the user registrations
separately if a YubiKey was also lost.

The Identity owner restores access under the approved SLA by independently
qualifying a replacement key, repeating enrollment and testing each route.
Reconcile registry serials, approvals and withdrawals against protected audit
records before restarting a restored issuer. Record service return and restored
protection separately. The local issuer does not distribute KRLs or terminate sessions.

<a id="remote-administration"></a>

## How is remote administration enabled?

**Work on:** the selected VPN/access gateway and an authorized administration workstation.
**Prerequisites:** independently tested console recovery, device enrollment and a supported gateway runbook.

1. Select and qualify the supported VPN/access gateway; no universal VPN installer is supplied.
2. Limit remote entry to the approved workstation/jump path, then separately authorize destinations/actions.
   Do not publish Proxmox, BMC, Vault or Kubernetes admin APIs directly to the Internet.
3. Record device enrollment and lost-device revocation. Test ordinary-user, guest, other-subnet
   and IPv6 denials, then VPN loss and independent console recovery.

Test denied access from ordinary users, guests, another client subnet and IPv6, plus VPN loss
and independent console recovery. Preserve host/gateway/security audit records for these actions;
query privileges must not allow original-log deletion. Remote entry is not required for a first
local-only deployment; mark it not selected until its actual implementation and checks exist.

**Stop/rollback:** revoke the new remote entry if isolation or recovery checks fail; retain local access.

## References

1. [FreeIPA user lifecycle and account disablement](https://www.freeipa.org/page/V4/User_Life-Cycle_Management).
2. [Keycloak LDAP connection failover](https://www.keycloak.org/docs/latest/server_admin/#connecting-to-multiple-ldap-servers-for-failover).
