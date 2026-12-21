# Enroll a workstation and issue ordinary SSH credentials

Use one protected Tier 0 issuer account, private directory, Keycloak client and
dedicated SSH user CA per audience. Only the issuer operator can run this CLI.
The workstation never receives the issuer's agent socket, client secret or registry.
The broker checks a current user and a separate device proof at each issuance.
It grants no administrator account, host login permission or network route by itself.

## 1. Prepare one audience

1. Keep the approved [recovery path](../../../operations/04-identity.md) available.
   Select one [human SSH policy](../../../development/passwordless-ssh.md) for
   `tier0`, `tier1` or `tier2`. Review the effective listener principals, address
   restrictions, host keys, jump forwarding allowlist and separate KRL distribution.
   Reject ambiguous hosts across audiences. Require synchronized clocks throughout.
2. Follow [workstation enrollment](workstation-ssh.md) for each UID. Independently
   verify the public key's TPM origin, non-exportability, workstation identity and
   approved device posture. Bind the key to one ordinary account, immutable federated
   subject, workstation and approved source address. Record evidence and expiries
   outside Git. One active key per person per audience is supported.
3. Apply the [passwordless client procedure](keycloak-passwordless.md) to a dedicated
   confidential client named `ssh-tier0`, `ssh-tier1` or `ssh-tier2`. Require an
   approved HTTPS callback and authorization code flow with PKCE S256. Set the
   required WebAuthn execution's reference value to `webauthn-passwordless` and
   configure the [Authentication Method Reference mapper](https://www.keycloak.org/docs/latest/server_admin/)
   and an audience mapper for the selected client. Include authentication time in
   access tokens. Verify that only successful passwordless authentication can
   produce that method reference. Never use a constant claim or another client's token.
4. Inspect the [introspection response](https://www.keycloak.org/securing-apps/oidc-layers)
   privately. Require active Bearer access, matching `iss`, `azp`, `aud`, `sub`,
   `preferred_username`, a current `sid`, the verified method in `amr`, and integer
   `auth_time`, `iat` and `exp`. Check `nbf` when present. Verify TLS using the
   controller's trusted roots. Missing claims block issuance.
5. The deployment owner supplies the approved OIDC callback, authenticated request
   transport, protected token input and return channel. These are site integrations.
   This implementation runs locally on the protected controller. Never expose the
   program as a shell, grant workstation users access to the controller, or use a
   pasted bearer token. Hold access closed if any of these controls is missing.

## 2. Stage the issuer

Run from the generated Tier 0 repository with the prepared controller, OpenSSH
client tools, Python 3, `ansible.utils` and its `netaddr` dependency. Initialize
the private variables and retain the existing `control_applications.yml` for the
Keycloak endpoint and realm.

```bash
bash scripts/init-local-files.sh --setup ssh-issuer
```

Set `ssh_issuer_home` to a new dedicated directory owned by the issuer, mode
`0700`, on protected local storage outside the checkout. Supply the reviewed
people in `ansible/group_vars/ssh_issuer.yml`. Use the same UID and Keycloak ID
as the enrolled client roster. Use the canonical two-field device public key,
the review reference, independent approval decisions and absolute UTC expiry
seconds for the device and grant. Select a positive lifetime of at most 300 seconds.

For audit-required use, set `ssh_issuer_audit` in those private variables before
the first initialization. It becomes `policy.json.audit`. Supply the
[issuer receipt profile and witness inputs](../../../engineering/audit-receipts.md#select-the-broker-and-state-evidence)
and check that the issuer Python environment supports `cryptography` Ed25519
verification. Authorize enrollment, issue and withdrawal at the independent
receiver. A local exercise without this selection cannot qualify these writes.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/ssh-issuer.yml \
  -e "@${routes:?Path to reviewed human_ssh input}" \
  -e "@${client:?Path to the audience passwordless client selection}" \
  -e @ansible/group_vars/ssh_issuer.yml
```

Review first. The play renders the corresponding [Shared listener configuration](../../../../shared/ansible/roles/human_ssh/tasks/listener.yml)
in a fresh private review directory. After approval set `ssh_issuer_action` to
`stage` and `ssh_issuer_approval` to `stage <client_id> <absolute-directory>`.
Repeat the play under the issuer account. This stages the
[local issuer](../../../../tier-0/ansible/roles/ssh_issuer/files/ssh_issuer.py),
[OpenSSH adapter](../../../../tier-0/ansible/roles/ssh_issuer/files/ssh_crypto.py)
and public policy. Reset the action and approval afterwards.

Provision `client.secret` and `user-ca.pub` in the issuer directory through
independent custody. Both must be regular files owned by the issuer, mode
`0600`. Use a separate P-256 SSH user CA. The private key remains behind the
dedicated signing agent identified by `SSH_AUTH_SOCK`. Verify its public pin
against the installed listener trust before use. Never forward the agent.

```bash
umask 077
issuer() { python3 -B "${issuer_home:?Set approved directory}/ssh_issuer.py" --home "$issuer_home" "$@"; }
issuer review
issuer init
```

Run `init` once for a new authority only. It refuses to overwrite the SQLite
registry. Preserve the registry, policy revisions, CA binding, retired keys,
pending transactions and serial history together. Never reinitialize a lost
registry under the old CA. Stop signing on missing, inconsistent or rolled-back
state. Restore under the Identity owner's SLA, reconcile withdrawals and serials
against the independent audit trail, then requalify before resuming.

## 3. Prove the device and request access

Use a fresh private exchange directory per request. Each invocation below that
reads an access token expects a protected, one-shot input stream from the
approved session integration on file descriptor 3. Arrange a fresh stream with
the **same access token** before each call. The CLI has no token argument.
Use only issuer-owned paths for received files.

```bash
issuer challenge --purpose enroll --uid samplea <&3 > enroll.json
```

Send the exact public challenge to the workstation. Have the user compare
the purpose, UID, subject, workstation, issuer, audience and device key before
[signing locally](workstation-ssh.md). Return the detached signature. Select
the nonce from the original issuer challenge. Complete within 120 seconds.

```bash
issuer complete --nonce "${nonce:?Original enrollment nonce}" --signature "$PWD/enroll.json.sig" <&3
```

Enrollment produces no certificate. Repeat the exchange for the selected target
using a fresh challenge and the current authenticated session. For example, with
the Tier 1 reference grant and a new protected stream for each invocation,

```bash
issuer challenge --purpose issue --uid samplea --target beta <&3 > issue.json
# After review and signature on the workstation, use this challenge's own nonce.
issuer complete --nonce "${issue_nonce:?Original issue nonce}" --signature "$PWD/issue.json.sig" <&3 > response.json
```

Accept output only on successful exit. Return the public lines in `certificates`
to the same authorized workstation. Check the names, serials and common deadline
before [delivery and listener verification](workstation-ssh.md#4-check-delivery-and-close-access).
Retain sanitized issuance records. A paired route reserves both serials and records
one issuance outcome. On exit 2 or an uncertain reply, withhold delivery and
[reconcile the original operation](../../../operations/06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt)
before considering a separate request. Reconciliation never releases a certificate.
A fresh proof and current grant are required for new issuance.

| Listener | Sole principal in the example | Required source | Sole extension |
| --- | --- | --- | --- |
| Direct Tier 2 target | `samplea@tier2:target:beta` | Workstation /32 | `permit-pty` |
| Tier 1 jump | `samplea@tier1:jump:jump1` | Workstation /32 | `permit-port-forwarding` |
| Tier 1 target | `samplea@tier1:target:beta` | Jump /32 | `permit-pty` |

Tier 0 uses its own jump and target in the same pattern. The issuer applies the
earliest of the configured lifetime, token expiry, five minutes from authentication,
device expiry and grant expiry. Refreshing a token cannot extend authentication
time. The listener still enforces the route, account, CA, KRL, session limits and
per-user `PermitOpen`. A jump can reach the destinations in that UID's reviewed
allowlist. The target certificate admits only its named listener.

## 4. Withdraw and verify

For an audited issuer, select the exact enrolled device. Obtain `key_id` from
the protected enrollment record. It is the lowercase SHA-256 digest of the normalized
two-field public key in ASCII without a newline. Verify the login and key together.

```bash
issuer withdraw --uid samplea --key-id "${key_id:?Reviewed enrollment fingerprint}"
```

Repeating that request reconciles only the named retirement. A pending receipt
does not reactivate the key. For the earlier local-only exercise use the UID alone.

```bash
issuer withdraw --uid samplea
```

Withdraw separately in every affected audience. This retires the device key and
invalidates pending requests. Revoke issued credentials through the applicable
KRL, close active sessions and remove obsolete grants independently. Repeat the
[operational checks](../../../operations/04-identity.md#how-is-an-ssh-workstation-withdrawn)
for each affected listener. A new key and independent review are required for
replacement. Recheck after changes to grants, workstation identity, CA or client.
