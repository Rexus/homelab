# Passwordless access and host administration

Every person signs in as an ordinary user. A lab operator can be authorized to switch
from `sam` to `sam_adm` on one lab server and run one diagnostic there. The same
person still signs in as `sam` everywhere else. A second account, a route into Control
and a root shell each need their own authorization.

[![YubiKey credentials and client software use the existing Keycloak and FreeIPA authorities and a proposed access broker](../../../../architecture/generated/control-services/PasswordlessAccess.svg)](../../../../architecture/generated/control-services/PasswordlessAccess.svg)

*Figure: The workstation uses a local credential to unlock, a user credential for sign-in and, only for an enrolled operator, a separate administrator credential. The broker checks account pairing and device eligibility before approving a target request.*
In SkyView, open [IdentityProductArchitecture.sysml](../../../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | Passwordless sign-in and elevation**.

**Implementation status.** [Stage 5](../../../deployment/stage-05-identity/README.md#20a-enroll-the-ordinary-user-and-both-keys)
provides a [Linux workstation profile](../../../deployment/stage-05-identity/procedures/workstation-fido2.md)
and a [Keycloak client flow](../../../deployment/stage-05-identity/procedures/keycloak-passwordless.md).
Both require supervised enrollment and site tests. The
[SSH policy renderer](../../../development/passwordless-ssh.md) and
[decision checker](../../../engineering/privileged-access-checks.md) work offline.
[Workstation binding and SSH issuance](../../../deployment/stage-05-identity/README.md#20b-bind-the-workstation-and-issue-ssh-certificates)
use the local issuer CLI. [Administrator approval and diagnostic dispatch](../../../deployment/stage-05-identity/README.md#20c-authorize-administrator-actions-on-the-target)
use a separate WebAuthn verifier and a target policy. The tools exchange protected files
in isolation. [Withdrawal and recovery](../../../operations/identity-withdrawal.md)
combine a local assessment with separately authorized actions at each owner. Live
enrollment, browser and OIDC callbacks, authenticated exchange, host enforcement and
coverage of every affected session still require site integration and qualification.
Keep the independent recovery route available throughout commissioning.

## Enroll a person and an endpoint

1. Verify the person through the authorized enrollment process. Create a unique FreeIPA
   `uid` and preserve its immutable identifier. Reserve the `_adm` suffix. Create a
   separate `<uid>_adm` only with an owner-approved pairing. Record both immutable IDs,
   permitted tier, resources, actions, owner and expiry. Re-evaluate the pairing after
   any rename, reprovisioning or reassignment. Never infer permission from a suffix.
2. Enroll a PIN-capable, non-biometric FIDO2 YubiKey in person. Enroll a second physical
   key independently for the same applicable uses and store it separately. Retain the
   device-to-registration mapping for revocation. Test each key separately. Registration
   of a replacement needs equivalent independent approval.
3. Enroll the managed Tier 2 workstation separately. Bind a non-exportable SSH key in
   its TPM to the person and device, verify provenance and possession, and keep the
   private key local. Require current device approval and a trustworthy endpoint before
   issuance. A known IP or a browser cookie alone is insufficient. New or replaced
   hardware needs a new binding.
4. Restrict an administration-capable workstation to managed software and approved
   destinations. Refuse privileged use from a general-purpose or compromised lab
   endpoint. A jump does not protect a session from malware on its originating client.

| Registration | Verifier | Purpose |
| --- | --- | --- |
| Local FIDO2 | Managed workstation PAM | Sign in or unlock as `uid` with PIN and touch |
| Ordinary WebAuthn | Keycloak at the approved HTTPS origin | Establish a bounded user session for applications and the broker |
| Administrator WebAuthn, if granted | Separate broker relying party | Approve a specific account switch or unrestricted operation as `uid_adm` |
| Device SSH key | Issuer and destination OpenSSH listener | Prove possession of the key bound to the approved workstation and short-lived user certificate |

The two [Yubico OTP slots](https://docs.yubico.com/yesdk/users-manual/application-otp/slots.html)
select short and long touches. Leave them outside this design. Use separate
[FIDO2 credentials](https://docs.yubico.com/hardware/yubikey/yk-tech-manual/yk5-apps-fido.html)
for each relying party and account. A single key shares its FIDO2 PIN and loss risk.
Verify [capacity on the selected firmware](https://docs.yubico.com/hardware/yubikey/yk-tech-manual/yk5-apps-storage.html)
before enrollment. For example, Yubico documents up to 100 discoverable FIDO2
credentials on firmware 5.7.4. Store public registration metadata with each verifier. Never collect
the PIN on a remote host or in the broker.

## First sign-in and session reuse

On the managed Linux reference client, qualify [pam_u2f](https://developers.yubico.com/pam-u2f/Manuals/pam_u2f.8.html)
with a protected system mapping, a stable local origin, `pinverification=1` and
`userpresence=1`. Require the module for the intended local login and unlock paths.
Check the entire PAM stack for bypasses, missing mappings, password alternatives and
unavailable devices. Preserve account, lockout and session checks. A successful local
PAM conversation does not create an OIDC session, a Kerberos ticket or an SSH certificate.

Use the [complete PAM decision](../../../../shared/ansible/roles/workstation_fido2/templates/auth.j2)
in the staged test service first. Withhold acceptance if a missing mapping, a
different origin, an absent key, touch alone or a password can satisfy the stack.
Test both keys individually at the console and on the graphical desktop.

For the existing [Keycloak deployment](../../../../tier-0/ansible/roles/control_applications/tasks/keycloak.yml),
review the dedicated client flow against the deployed version of the
[Keycloak administration guide](https://www.keycloak.org/docs/latest/server_admin/).
Configure the passwordless WebAuthn policy with the approved relying party ID, HTTPS
origin, cross-platform authenticators and required user verification. Restrict enrollment
to the approved hardware profile with validated attestation and trusted metadata.
Use supervised passwordless registration. Make the passwordless authenticator mandatory
for a fresh human login. Check client overrides, direct grants, account recovery,
credential registration and alternative flows for weaker entry. Keep directory
federation read-only. Prevent direct application login as the paired administrator.

The selected client requires WebAuthn on each new browser authorization. An existing
realm cookie cannot skip that execution. Test application session reuse separately.
Before extending reuse to other applications or short-lived SSH requests, check
issuer, subject, audience, session age,
authentication method and current policy before reuse. A local login and the first
browser sign-in can each require a PIN prompt. A touch alone proves presence. The
[WebAuthn verification flag](https://www.w3.org/TR/webauthn-3/#sctn-verifying-assertion)
does not identify the verification method or guarantee a new PIN entry. Require fresh
user verification for elevation and test actual prompts on the selected device and OS.
Never cache a PIN to achieve single sign-on.

## Enter and elevate on a managed Linux host

Use the [route and operating checks](../../../operations/04-identity.md#how-does-an-operator-reach-a-managed-host)
and the [listener reference](../../../development/passwordless-ssh.md). The
[issuance procedure](../../../deployment/stage-05-identity/procedures/ssh-issuer.md)
covers steps 1 and 2. The [elevation procedure](../../../deployment/stage-05-identity/procedures/administrator-elevation.md)
explains the checks on the final host. The following sequence describes intended operation
after commissioning.

1. The workstation proves possession of the registered device key. The broker validates
   the current ordinary sign-in, device status, destination, route and current owner grant.
   Issue a short-lived [OpenSSH user certificate](https://man.openbsd.org/ssh-keygen#CERTIFICATES)
   for that key and one exact principal per listener. Separate the SSH signing authority
   from the X.509 CA. Limit the certificate's permissions to the selected role. Check the
   host identity for every hop. Keep the CA and workstation private keys off the jump.
2. Connect as `sam`. Reach a permitted Tier 2 target directly. For Tier 1 or Tier 0 use
   only that tier's restricted [ProxyJump](https://man.openbsd.org/ssh_config#ProxyJump)
   and a second independent target certificate. The client authenticates to both.
   The jump relays the connection without a shell or forwarded agent. A random lab
   server cannot become the workstation by holding a user's ordinary session.
   [PermitOpen](https://man.openbsd.org/sshd_config#PermitOpen) limits the relay to
   the UID's listed destinations. It cannot require a particular client command or
   prove the original device to a target that sees the relay as its source. Verify
   the independent device-bound target certificate and network isolation. A normal
   shell can originate connections even with SSH forwarding disabled.
3. On the final host, request the switch from `sam` to `sam_adm`. Bind the request
   to the original SSH admission and the target's Linux audit session. The
   [su PAM service](https://man7.org/linux/man-pages/man1/su.1.html) checks the original
   identity, current caller, exact target, account pairing and grant. Cover both
   `su` and `su-l` and deny alternative routes, including direct
   console or SSH login as an administrator or root. Lock the root password and disable
   direct root entry. Keep the system's UID 0 for explicitly authorized operations.
4. The destination authenticates itself to the broker over protected transport. The
   broker binds a fresh unpredictable challenge to both identities, enrolled client,
   destination and tier, original session, exact action, nonce and expiry. Present those
   details in the trusted workstation interface. Reject unsolicited prompts. Verify the
   distinct admin registration at the admin origin, challenge, signature, relying party,
   presence and user verification. Consume the challenge atomically. A dedicated
   decision authority signs the result independently of the SSH user CA. The target
   verifies its public pin and consumes the approval once for `su - sam_adm`. Deny
   missing, replayed, expired or changed requests, including when a verifier is unavailable.
   The server cannot use a workstation USB key through ordinary remote PAM. Do not send
   a PIN, simulated password, forwarded agent or reusable approval to the server.
5. The paired account starts with no blanket privileges. Require a current scoped grant
   for each complete command and argument list. For example, permit only
   `/usr/bin/systemctl --no-pager is-active sshd.service` in the diagnostic case.
   Protect binaries, configuration, parent paths and environment. Exclude wildcards,
   writable execution paths, editors, interpreters, other service actions and shell
   escapes. Review the effective [sudoers policy](https://man7.org/linux/man-pages/man5/sudoers.5.html)
   including inherited groups and cached authorization. The selected sudo rule permits
   only a helper without arguments. The helper consumes a one-use permit in the current
   switched session and selects the exact diagnostic from a protected catalog.
6. Treat a shell, unrestricted execution and equivalent rights as a different grant.
   Only a separately authorized administrator can request [`sudo -i`](https://man7.org/linux/man-pages/man8/sudo.8.html)
   with another fresh, action-bound approval. The selected profile evaluates this
   request for review only. Neither `sudo -i` nor `sudo su root` is executable through it.
   Once someone has an unrestricted root shell, the local command restrictions cannot
   contain them. Retain independent audit records and terminate the session on withdrawal.

## Commission access before IAM

Use the [Foundation management path](../../../deployment/foundation/README.md)
and an approved workstation key for the named bootstrap account. Record its owner,
destination, activation and expiry. A key enrolled for provisioning confers no
post-enrollment jump, administrator or interactive root permission. Inventory any
existing installer account or broad automation grant separately and document any
conflict before accepting the host. Do not silently disable the last working route.

- Where a temporary local password is needed, generate an independent random value per
  person, host and privilege level, with at least 15 characters. Keep it in approved
  private custody accessible before hosted services start. Reject common or compromised
  choices, rate-limit failures and protect verifier storage. Allow use only within the
  approved commissioning window for local authentication or a scoped switch. Keep
  remote password authentication and direct root login disabled.
- Test ordinary access, administrator approval and refusal, a separately enrolled spare
  and independent recovery. Remove temporary grants, authorized keys, passwords and
  retained sessions. Preserve evidence of refusal and unrelated access. Declare
  handover only after those checks pass. Never reopen commissioning on an IAM outage.
- Track installation secrets such as the Directory Manager password, service identities,
  cluster recovery credentials and provisioning API tokens with their respective owners.
  No one should use these shared authorities for everyday interactive work.

## Loss, withdrawal and acceptance

Before rollout, each service owner approves the affected paths and their withdrawal
windows. Define overall and idle session limits, credential lifetimes and revocation
freshness separately. A short credential lifetime cannot close an existing session.
Use the [withdrawal procedure](../../../operations/identity-withdrawal.md) to compare
the owner's inventory with the newest evidence from every enforcement point.

| What changed? | What must stop? | What must remain possible? |
| --- | --- | --- |
| One grant withdrawn | The selected operation, including pending and previously authorized access | The same person's unrelated approved work |
| Person leaves | All personal identities, delegations, credentials and active sessions | A different authorized person's work |
| Authenticator lost | Every affected local, ordinary and administrator registration and dependent session | Independently authorized use of a separately enrolled spare or recovery path |
| Workstation lost | The device binding, affected SSH credentials, approvals, relays and target sessions | Access from an independently approved replacement after enrollment |
| Authority unavailable | Dependent authorization without current proof | Independent recovery and unaffected services |

Measure each path from the approved withdrawal decision to the last required
confirmation. Verify refusal of new requests, denial of prior credentials and
termination of affected sessions. Missing evidence leaves the path open. Late
closure ends exposure while preserving the missed deadline.

For a loss, the [independent recovery path](../../../operations/04-identity.md)
uses its own approved SLA start event. Measure service return and restored
protection separately. Recheck old access denial, replacement enrollment and
independent spare custody before closing a credential incident.

| Design decision | Guidance and evidence |
| --- | --- |
| Verify the person and the endpoint at each boundary | [NIST SP 800-207](https://csrc.nist.gov/pubs/sp/800/207/final) informs separate subject and device decisions. Reject a known person on an unknown client and a known device without a grant. |
| Require hardware-backed MFA and bound session reuse | [SP 800-63B-4 §2](https://pages.nist.gov/800-63-4/sp800-63b/aal/) informs the phishing-resistant choice and session policy. Its AAL2 guidance recommends at most 24 hours overall and one hour idle. This design makes phishing resistance mandatory for routine sign-in. |
| Distinguish the local activation PIN from a temporary account password | [SP 800-63B-4 §3](https://pages.nist.gov/800-63-4/sp800-63b/authenticators/) informs activation, the single-factor password floor, blocklisting and throttling. Verify both the authenticator policy and the verifier independently. |
| Handle registration, replacement and loss | [SP 800-63B-4 §4](https://pages.nist.gov/800-63-4/sp800-63b/events/) informs controlled binding and invalidation. Retain redacted findings, never an assertion, secret or PIN. |

These mappings guide the design. They establish no NIST assurance rating. The
[verification cases](../../../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml)
separate technical evidence from the operator's and owner's validation of workload,
prompt frequency, recovery effort and risk. Run only authorized isolated tests first.
Keep unimplemented controls and missing observations open.
