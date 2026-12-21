# Check one privileged access decision

Use the [offline checker](../../scripts/skyview/check_privileged_access.py) to review
one SSH login, account switch or sudo request against the target owner's approved
scope. It supports [HL-REQ-IDENTITY-PASSWORDLESS and HL-REQ-IDENTITY-HOST](../../architecture/model/platform-services/identity/IdentityRequirements.sysml)
and the [assessHostAccess case](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml).

**Keep this checker outside the login path.** It compares records from trusted
reviewers. It cannot authenticate their authors, verify signatures, consume nonces,
enforce revocation or install policy. Never use a match as an access token.
Keep records outside Git. Supply only public handles and non-secret findings.
Exclude passwords, PINs, keys, live challenges and bearer credentials.

The [administrator elevation procedure](../deployment/stage-05-identity/procedures/administrator-elevation.md)
uses a separate WebAuthn verifier, signed switch approval and protected target state.
The [diagnostic catalog](../../shared/ansible/roles/host_elevation/files/elevation_commands.py)
defines the complete argument vectors below. The sudo helper takes no arguments.
Record the diagnostic it actually dispatches in `argv`. Keep review records
separate from authentication and permit files.

## Run a review

Set `private` to the protected directory for one attempt. From the upstream checkout,
run the following command against three UTF-8 JSON objects.

```bash
python3 scripts/skyview/check_privileged_access.py \
  --policy "$private/policy.json" --request "$private/request.json" \
  --evidence "$private/evidence.json"
```

Exit zero means the supplied records matched this action. Check `status`, `action`
and all three file digests. Both `enforcement` and `siteAcceptance` remain
`unassessed`. On `withheld` or any error keep the refusal and investigate its
cause. The [synthetic examples](../../tests/test_privileged_access.py) use disposable
records. Run them with `PYTHONPATH=tests python3 -m unittest test_privileged_access`.

## Bind a request to one owner decision

The target owner supplies the policy independently of the caller. Record `owner`,
`approved`, `approvedAt`, `expiresAt`, positive integer `maxAgeSeconds`, `issuer`,
`uid`, `loginCredential`, `client`, `deviceKey`, `target`, integer `tier`, `jump`
and `sshAllowed`. Use a normal personal UID allowed by the [SSH renderer](../development/passwordless-ssh.md).
Set `admin` to null for login alone. Here `issuer` identifies the broker attesting
to the reviewed findings. Require separate upstream verification of the Keycloak
and admin relying party IDs, origins, account bindings and challenges before
trusting any proof record. The checker cannot perform those ceremonies.
An approved mapping supplies `admin.uid` equal to `<uid>_adm`, a distinct
`admin.credential`, `admin.switchAllowed`, a list of `admin.commands` and a
separate Boolean `admin.rootShell`. The two personal credential handles and the
enrolled workstation key identify three separate credentials.

The caller supplies exactly `login`, `client`, `target`, `jump`, `session`, `nonce`,
`action`, `account` and `argv`. Always SSH as `login = uid`. Tier 0 and Tier 1
require the exact named jump. Tier 2 local access requires `jump: null`.
No role or grant belongs in the request.

| Action | Required account and session | Exact `argv` |
| --- | --- | --- |
| `login` | Normal UID, no prior switch | `[]` |
| `switch` | Request the mapped admin UID from a normal session with fresh client proof | `[]` |
| `sudo` | Currently switched admin, approved command only | `showEffectiveUid` allows `["/usr/bin/id","-u"]`. `checkSshService` allows `["/usr/bin/systemctl","--no-pager","is-active","sshd.service"]`. |
| `rootShell` | Currently switched admin with explicit `rootShell: true` and a fresh `rootProof` | `["/usr/bin/sudo","-i"]` |

The checker executes no commands. A `rootShell` match represents a separately
reviewed request. The selected Linux profile excludes it from dispatch even when
all evidence matches.

## Supply independently verified findings

- **Operation.** Bind the exact files with lowercase `policySHA256` and
  `requestSHA256`. Record `observedAt`, operation `expiresAt` within policy expiry
  and matching `nonce`. Confirm `policyVerified`, `grantsCurrent`, `operationBound`
  and `nonceConsumedOnce` only from the responsible authorities. The nonce field
  identifies a one-time challenge. A trusted verifier must bind the entire operation
  to it and enforce single use. Rereading a file cannot detect replay.
- **Device.** Match `device.client` and `device.key` to the approved workstation
  and `deviceKey`. Confirm `device.enrolled` and `device.proofVerified` separately.
- **Session.** Match `session.id`, `login`, `issuer`, `client`, `deviceKey`, `target`,
  `tier` and `jump`. Confirm `current`, `normalLoginVerified`, `routeVerified` and
  `hostKeysVerified`. Require `forwarding: false` to exclude credential or agent
  delegation and target forwarding. The approved relay through the selected jump
  to the exact target remains permitted. Record `account`, `loginNonce`, `switchNonce`
  and `switchVerified`. Before switching the last two are null and false.
- **Personal proofs.** Each `loginProof`, `stepUp` or `rootProof` binds `uid`, `credential`,
  `issuer`, `client`, `deviceKey`, `target`, `session`, `purpose`, `nonce`,
  `verifiedAt` and `expiresAt`. Require `verified`, `yubiKeyFido2`, `pinVerified`,
  `userPresent`, `userVerified`, `clientBound` and `credentialCurrent`. Set
  `pinVerified` only when the external verifier independently qualifies PIN use
  for that ceremony. [User verification](https://www.w3.org/TR/webauthn-3/#user-verification)
  also supports other methods. A verification flag alone cannot establish PIN use.

Login uses purpose `login` with its own nonce and `stepUp: null`. A switch needs
a later proof with purpose `switch`, the mapped admin credential and a new nonce.
Each sudo decision needs that verified switch and another operation nonce.
For `sudo -i`, require a third proof under `rootProof` with purpose `rootShell`.
The same mapped admin credential must confirm the new request nonce in the same
session strictly after the switch. Omit `rootProof` on all other requests. Use
timestamps with UTC offsets. Every proof and the observation must be current
within the approved age limit. Expiry excludes the deadline itself.

The [existing SSH template](../../shared/ansible/roles/host_security/templates/sshd_config.j2)
disables forwarding. [OpenSSH ProxyJump](https://man.openbsd.org/ssh_config#ProxyJump)
uses TCP forwarding on the jump host. A separately qualified route restricted
to the approved target is required before claiming that integration works.

## Check what remained after withdrawal

A matched decision only describes the reviewed instant. For a later loss or
withdrawal, correlate the original account, device, destination, session and
operation with the [independent withdrawal assessment](../operations/identity-withdrawal.md).
Check that pending approvals cannot complete, no new permit can be issued and
affected active sessions are gone. Clearing pending permits alone cannot establish
process or tunnel closure. Preserve unrelated authorized access and retain each
owner's last confirmed observation against the original deadline.
