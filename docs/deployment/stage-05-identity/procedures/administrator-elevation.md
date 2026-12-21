# Authorize administrator actions on one Linux target

Start with [ordinary SSH admission](ssh-issuer.md). The user signs in as `samplea`.
The target owner can grant that person a switch to `samplea_adm` on `beta` in
Tier 1. Access to another host or tier requires its own grant. Most people have
no such assignment. Leave direct administrator and root login disabled.

**Commissioning status.** The controller plays prepare review files. The broker and
target programs implement the approval exchange locally. A site still needs a
trusted SSH admission and session collector, current directory and grant feeds,
an authenticated target-to-broker channel and a protected WebAuthn browser service.
Keep elevation disabled until these are integrated and the independent recovery
route has been tested. Never give either login account access to the control CLIs,
signing agent, private files or their input streams.

## 1. Prepare the candidates

Use the approved controller with the Shared and Tier 0 repositories side by side.
Keep the existing independent SSH and console recovery route. Record the current
PAM stacks, effective sudo policy, NSS accounts, SELinux policy, configuration
revision and owner-approved rollback plan before any authorized installation.

From Shared, use a protected variables file with `host_elevation_admins: [samplea_adm]`.
Derive this list from the active paired accounts for this target. Exclude ordinary,
unassigned and revoked accounts. With no assignments, remove access through the
separate change process. An empty render is refused.

For the audited selection also set `host_elevation_audit` to the
[target client profile](../../../engineering/audit-receipts.md#prepare-an-enforcing-target).
Use the target's own producer credentials and store identity. Leave this input
absent only for a local exercise that makes no receipt claim.

```bash
ANSIBLE_ROLES_PATH="$PWD/ansible/roles" ansible-playbook -i localhost, \
  ansible/playbooks/host-elevation.yml -e "@${policy:?Private roster path}"
```

The [Shared role](../../../../shared/ansible/roles/host_elevation/tasks/main.yml)
uses the controller's `/usr/sbin/visudo` to validate the sudoers syntax. Check
the printed private directory for `paired-su.pam` and `diagnostics.sudoers`.
Check for `elevation_commands.py`, `elevation_state.py`, `linux_elevation.py`,
`terminate_session.py`, `target_receipt.py` and the shared `audit_receipt.py`.
The audited selection also produces a validated `audit.json`. The play installs
nothing on the target. From Tier 0, review the [broker assembly](../../../../tier-0/ansible/roles/admin_approval/tasks/main.yml).

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/admin-approval.yml
```

Review the separate private directory. It contains the approval verifier,
the same command definitions and target request code used by Shared, the
existing issuer reader and its [dependency manifest](../../../../tier-0/ansible/roles/admin_approval/files/requirements.txt).
Use an isolated Python 3.12 environment with the pinned packages from the approved
software source. Require `python -m pip check` to pass there. Both sites need
OpenSSH client tools. Keep Linux-PAM, sudo and SELinux enabled on the target.

## 2. Establish independent approvals

Authorize one protected broker directory per issuer audience and an independent
target directory. Each is mode `0700` with private, single-link regular files
mode `0600` owned by the service account. Protect all parent paths and code from
user writes. Keep state outside Git. Retain the broker counters and consumed
requests across restarts. Synchronize clocks. All times below are UTC epoch seconds.

1. Verify the personal account and its optional paired directory account. Check
   unique Linux IDs and effective groups. Neither account may inherit unreviewed
   rights. Disable direct SSH, unrelated login and password fallback for the pair.
2. Enroll a **distinct administrator credential** on the primary and independently
   stored spare key at the dedicated approval HTTPS origin. Use the exact hostname
   as RP ID. Supervise both registrations. Verify hardware attestation, key custody,
   PIN policy and user verification independently. A user verification flag alone
   cannot establish that the authenticator used a PIN. Retain the registration
   records and current revocation status privately. The verifier accepts
   discoverable ES256 credentials with a user handle, no backup eligibility and a
   strictly increasing counter. Qualify the browser and both keys before use. [1]
3. Use a dedicated P-256 approval key held by a separate local agent. Pin its
   canonical two-field OpenSSH public key as `approval.pub` on the broker and
   `broker.pub` on the target. Independently compare fingerprints. Keep this key
   separate from SSH user CAs, workstation keys and WebAuthn credentials. Never
   forward the agent. Approval signatures use namespace `homelab-admin-v1`. [2]
4. Run the broker under the authorized issuer operator with protected access to
   the existing [issuer registry](ssh-issuer.md#2-stage-the-issuer). Isolate its
   signing socket from the certificate signer. The broker rechecks the approved
   device binding and issued target serial against that registry at approval.
   A certificate record alone does not demonstrate admission.

## 3. Bind the target, active session and broker

Before the first target initialization, place the reviewed `audit.json` in the
target state directory for an audited selection. Prepare its owner-only `audit/`
inputs. Compare the approved profile digest, authority and allowed producer
operations separately from the broker's. Keep an existing registry and its
original profile together. A local registry requires a reviewed migration.

The target's `policy.json` contains one owner-approved scope. For example, the
following deliberately expired grant illustrates a lab diagnostic. Supply the real
deadline through private policy. Keep `root_shell` false for ordinary diagnostics.

```json
{
  "target": "beta", "audience": "tier1", "jump": "jump1",
  "grants": {
    "samplea": {
      "subject": "person-1", "admin": "samplea_adm", "admin_subject": "operator-1", "paired": true,
      "commands": ["checkSshService"], "root_shell": false, "until": 0
    }
  }
}
```

Use the assigned jump for Tier 0 and Tier 1. Set `jump` to null for Tier 2.
Each grant binds the immutable ordinary subject and a different immutable administrator
ID. Recheck both against the live directory, including after any account recreation.
Keep the approved scope identical
in the broker's `policy.json` under `scopes.beta`. A changed scope invalidates
outstanding requests. The broker's other fields are as follows.

| Field | Required source |
| --- | --- |
| `issuer_home` | Absolute private state directory for the matching step 20b issuer |
| `origin` | Dedicated HTTPS origin without a trailing slash, distinct from ordinary Keycloak sign-in |
| `admins.samplea_adm` | Current directory pairing with `subject` and `admin_subject`, both ordinary credential IDs in `ordinary_ids`, independently established `hardware_reviewed` and `pin_policy_verified` Boolean decisions |
| `admins.samplea_adm.primary` and `.spare` | Different `id` and `public_key` values, same `user_handle`, registration `counter` and approval expiry `until`. Use unpadded base64url for the credential ID, canonical public COSE key and user handle. Never supply private keys. |
| `audit` | Select the [pinned broker profile](../../../engineering/audit-receipts.md#select-the-broker-and-state-evidence) on a new registry for switches, root assessments and key retirement. Require a separately audited SSH issuer. |
| `retirement` | Earlier retirement-only profile. Keep this field exclusive with `audit`. It cannot qualify an approval. |

Decide the classification before initialization. The ordinary local registry can
exercise withdrawal in isolation. Keep audit-required use closed until the independent
authority, owner storage and witness process have passed site checks. Preserve
existing state during any separately reviewed migration.

With `audit`, completion withholds the signed response until both authorities
confirm the original and the current request remains eligible. A root assessment
grants no shell. Local target command authorization remains a separate decision.
On exit 2 [reconcile the original operation](../../../operations/06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt).
Do not submit the assertion twice.

The trusted target collector must create and maintain `session-<id>.json` for one
admitted ordinary session. Require these exact fields.

| Fields | Authority |
| --- | --- |
| `login`, `subject`, `target`, `audience`, `jump` | Correlated ordinary identity, verified listener and approved route |
| `boot`, `session` | Current kernel boot UUID and positive decimal audit session ID string set at SSH login |
| `serial`, `key_id` | Admitted target certificate serial as an integer and the issuer registry's lowercase SHA-256 digest of the canonical two-field device public key |
| `admitted`, `expires`, `verified` | Verified admission time and the earliest authorized session or certificate deadline, at most 300 seconds later. Set the Boolean only after independent checks. |

Never source this record from the caller or their shell environment. Invalidate
it immediately on disconnect, account or key withdrawal, grant expiry or loss
of the session feed. Reject stale or missing inputs. Preserve the SSH login UID
and audit session across both transitions. [3]

## 4. Exercise one decision

Use the following commands only in an authorized isolated integration environment.
The broker and target operator use separate protected shells. Set `broker_code`
to the assembled review directory, `target_code` to the complete Shared candidate directory
and each home to its dedicated state directory. Keep code imports and Python
environment under the operator's control. Use a fresh private exchange directory.

```bash
umask 077
broker() { python -B "${broker_code:?}/admin_approval.py" --home "${broker_home:?}" "$@"; }
target() { python3 -B "${target_code:?}/elevation_state.py" --home "${target_home:?}" "$@"; }
```

Run `broker init` and `target init` once under their respective owners. Both
refuse to overwrite an existing registry. Stop on lost or rolled-back state.

1. At the target, obtain the audit ID from the trusted session collector.
   Bind the request to that session and send it through the authenticated channel.

   ```bash
   target request --session "${sid:?}" --action switch > request.json
   ```

2. At the broker, authenticate the requesting target and current workstation.
   Require a separate administrator ceremony. Select `spare` only for an
   independently qualified spare. Never substitute an ordinary login assertion.

   ```bash
   broker begin --slot primary < request.json > challenge.json
   ```

   On the workstation, present the verified person, pair, device, destination,
   audience and action for review at the approved origin. Use the returned
   `publicKey` options for a top-level WebAuthn authentication with user verification
   required. Send the JSON assertion to the same broker. Select the nonce from the
   original target request. No PIN, reusable approval or USB device goes to the host.

   ```bash
   broker complete --nonce "${nonce:?}" < assertion.json > decision.json
   ```

3. Return only the signed decision to the originating target. Complete the whole
   switch within 60 seconds or the earlier applicable deadline. Start a new
   request on any failure. A new request supersedes a pending one in that session.

   ```bash
   target accept --session "$sid" < decision.json
   ```

   Only after an independently authorized installation of the reviewed PAM gate
   can the ordinary user run `su samplea_adm`. The gate consumes one approval.
   For an audited target, confirm the switch has its own `target.authorize`
   receipt. Test expiry and a changed identity during PAM handoff. Confirm the
   target discards the affected switch without consuming another session's grant.
   Verify the account and session phases separately. Close the switch on failure
   or exit. A successful authentication alone does not prove a running shell.

4. For a diagnostic, the protected target service requests one exact command on
   behalf of that switched session. Check current authorization again. No new
   key prompt is needed while the approved switch and all grants remain current.

   ```bash
   target request --session "$sid" --action sudo --command checkSshService
   ```

   The paired account invokes only `sudo -n /usr/local/libexec/homelab/linux_elevation.py`.
   The dispatcher takes no arguments. It consumes the pending permit once and selects
   the complete argument list from the [closed catalog](../../../../shared/ansible/roles/host_elevation/files/elevation_commands.py).
   Expect a second local authorization and receipt on the audited target. Verify
   the selected command, outcome and audit correlation independently. If either
   transition fails, [resolve its evidence](../../../operations/04-identity.md#when-can-a-target-release-a-command-or-confirm-closure)
   before requesting another task. A recovered receipt cannot release a permit.

5. To assess an explicitly granted unrestricted request, repeat the ceremony with
   `--action rootShell` and a new assertion from the same registration used for
   the switch. Expect `assessed-only` and execution
   disabled. No rule grants `sudo -i`, `sudo su root` or another unrestricted path.
   At logout or withdrawal, freeze privileges with `target close --session "$sid"`.
   Closing blocks that audit session for the rest of this boot. Preserve the
   admission record until the owner confirms the login and its processes ended.
   For an active login use the [target termination procedure](../../../operations/identity-withdrawal.md#end-a-target-session)
   before retiring the record.

## 5. Qualify the Linux boundary

Before activation, independently review both `su` and `su-l` stacks. Keep the
mandatory gate ahead of any successful authentication path, reject user-supplied
PAM environment values and retain account, session and SELinux checks. The
[adapter](../../../../shared/ansible/roles/host_elevation/files/linux_elevation.py)
expects root-owned protected code under `/usr/local/libexec/homelab/` with the
executable dispatcher and its five sibling modules, and protected state under
`/etc/homelab/elevation`. Confirm LF line endings and the isolated interpreter.
On EL10 verify the approved system `python3-cryptography` package is available
under the protected distribution paths used by the receipt client. Test witness
latency and local account lookup under the original deadlines. Reject a late
reply even if the authority accepted the terminal.
Verify the effective sudo policy including inherited groups and directory rules.
The single passwordless entry accepts no arguments. It cannot authorize itself
without a live switched session and a one-use permit. [4][5]

Exercise denial for a missing mapping, wrong tier, changed target, revoked device,
wrong key, expired session, password fallback, reused approval, altered arguments
and an unapproved shell. Validate both diagnostics against the effective host policy.
Record attempts and outcomes in protected logging without assertions or secrets.
Keep denial in force on an incomplete check. On failure revert the isolated candidate,
retain the independent recovery path and follow [Identity operations](../../../operations/04-identity.md).
The [automated checks](../../../../tests/test_elevation.py) use disposable agents
and simulated admissions. Site enforcement, usable prompts and recovery need their
own verification and owner acceptance.

## References

1. [WebAuthn assertion verification and authenticator data](https://www.w3.org/TR/webauthn-3/#sctn-verifying-assertion)
2. [OpenSSH detached signature operations](https://man.openbsd.org/ssh-keygen)
3. [Linux-PAM login identity](https://man7.org/linux/man-pages/man8/pam_loginuid.8.html)
4. [Linux-PAM external authentication checks](https://man7.org/linux/man-pages/man8/pam_exec.8.html)
5. [sudoers argument and environment policy](https://man7.org/linux/man-pages/man5/sudoers.5.html)
