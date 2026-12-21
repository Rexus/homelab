# Step 21b: Hardware-backed authentication

Review the [passwordless access design](../../reference/capabilities/09-identity/02-passwordless-access.md)
against each installed consumer and the
[existing identity authority](../stage-05-identity/README.md#figure-identity-federation).
Keep independent recovery available throughout. This step records which controls have evidence
and which remain open. It does not activate authentication or grant access.

**Working repository:** `<prefix>-tier-0` (source: `tier-0/`) for identity integration.
Start with the [Stage 5 workstation and browser checks](../stage-05-identity/README.md#20a-enroll-the-ordinary-user-and-both-keys).
Repeat authorization and denial checks at each secrets consumer.

<a id="hardware-backed-user-authentication"></a>

**Branch from:** [Step 21](README.md#step-21-accept-access-and-independent-recovery), after directory and recovery access work.
**Change:** Record the identity, route, privilege and recovery checks for each selected service.
**Return:** [Action 21](README.md#step-21-accept-access-and-independent-recovery) to continue with service access and recovery checks.

**Design:** [identity and authentication](../../reference/capabilities/09-identity/README.md).

## Table of contents

- [Purpose](#purpose)
- [Default position](#default-position)
- [Recommended path](#recommended-path)
- [YubiKey OTP path](#yubikey-otp-path)
- [YubiKey PIV path](#yubikey-piv-path)
- [SSH certificate path](#ssh-certificate-path)
- [Credential delegation rule](#credential-delegation-rule)
- [Read more](#read-more)
- [References](#references)

## Purpose

Check the entire human access path. A successful workstation login leaves the service,
remote shell and privileged operation to authorize their own requests. Record each result
against the same person, destination, tier and approved task.

## Default position

The selected human path uses passwordless MFA. FreeIPA supplies directory identities.
Keycloak verifies the ordinary user's WebAuthn credential.[8] Each service still checks its
own permissions. A hardware key's PIN unlocks its local verification function. Keep that
PIN off remote hosts and out of records.

Before central identity is commissioned, keep any temporary local password in a private
vault, under a named, expiring grant. Require at least 15 characters and separate secrets
for different privilege levels. Never enable password SSH. Verify replacement and recovery
access before closing those grants, credentials and sessions within the approved window.
Loss of the identity provider must never reopen the temporary path.

## Recommended path

Use independently observed results from an authorized pilot. Keep a separately enrolled spare
under independent custody and verify the recovery path before retiring bootstrap access.

| Boundary | Positive and negative checks |
| --- | --- |
| Linux workstation | PAM verifies PIN and touch using the local FIDO2 registration. Reject missing verification and unapproved clients. |
| Service sign-in | Verify ordinary passwordless WebAuthn at Keycloak, then allowed and refused operations at the consumer. Recheck retained sessions after group withdrawal. |
| Remote shell | Follow the [SSH certificate path](#ssh-certificate-path). Reject direct privileged entry, unapproved destinations and expired certificates. |
| Account switch | At the target, `su - <uid>_adm` requires a current personal pairing and grant for that resource and tier. An external broker verifies fresh administrator WebAuthn from the trusted client and binds approval to this target and switch. Reject replay and reuse of the ordinary credential. |
| Elevation | Deny ordinary sudo. Under the switched identity verify the exact command and arguments. Deny `sudo -i` and equivalent unrestricted execution without a separate root-shell grant. |

Use distinct registrations for workstation access, ordinary WebAuthn and administrator WebAuthn.
One physical key can carry separate credentials. For loss or expiry verify closure of affected
credentials and sessions, access with a replacement and restoration of spare custody.

**Keep unverified controls open.** The SSH review below cannot establish client enrollment,
certificate issuance, target enforcement, broker approval or recovery. OTP and PIV below
are separate compatibility options. Neither qualifies this ordinary human path.

## YubiKey OTP path

Use this only in a separately authorized compatibility pilot. Keep password-based OTP
outside the selected login and recovery policies.
FreeIPA supports OTP token workflows and a YubiKey-specific token enrollment
command where the required tooling is available.[1]

Typical flow:

1. Verify normal password login for the user.
2. Enroll a YubiKey OTP token for the user from the FreeIPA CLI or Web UI.
3. Set the user's authentication type to require OTP.
4. Test login through an SSSD-enrolled Linux client.
5. Document token replacement and lost-token recovery before broader rollout.

Example CLI shape:

Run only on **the authorized pilot workstation** as the named token enroller.

```bash
kinit
ipa otptoken-add-yubikey --owner alice
ipa user-mod alice --user-auth-type otp
```

Use the exact command variants supported by the FreeIPA version in the target
distribution. Limit this example to one non-admin pilot user.

## YubiKey PIV path

Evaluate this separately for a service that requires smart-card compatibility.
It supplies no approval for the paired administrator switch.

YubiKey PIV exposes a smart-card interface where private key operations happen
on the device through standards such as PKCS#11.[2][3] Red Hat IdM supports
smart-card authentication with user certificates issued by the IdM CA or by an
external CA trusted by IdM.[4]

Typical flow:

1. Decide which CA issues user authentication certificates.
2. Generate the PIV key on the YubiKey, normally in slot `9a`.
3. Create a CSR from the YubiKey-held key.
4. Issue the user certificate from the chosen CA.
5. Add the certificate to the FreeIPA user.
6. Configure enrolled Linux clients for smart-card authentication.
7. Test login, lockout, revocation, and lost-key recovery with one pilot user.

Do not start by importing private keys into user hardware keys unless the
certificate policy explicitly allows it. Prefer keys generated on the device.

## SSH certificate path

1. Verify the approved, enrolled workstation and its TPM-backed SSH key. Check that the SSH
   authority issued a short-lived user certificate for the ordinary account and intended
   destination. An uploaded public key alone cannot satisfy this check.[5][6]
2. Verify the destination tier's approved `ProxyJump` route for Tier 1 and Tier 0.[7]
   Deny direct access to either tier and attempts through a different tier's jump host.
   A Tier 2 destination may accept an explicitly approved direct route.
3. Check both listeners against the [offline SSH review](../../development/passwordless-ssh.md)
   where applicable. Verify the accepted CA, source, principals, expiry and revocation
   independently at each listener. Reject raw user keys, password login, `root` and
   `*_adm` logins. Record live enforcement separately from rendered policy.

## Credential delegation rule

Avoid designs where users give reusable passwords to services so the service
can act as them later.

Keep each credential with its intended consumer.

| Need | Preferred pattern |
| --- | --- |
| Linux login | Local PAM registration on the approved workstation |
| service-to-service auth | service principals, keytabs, certificates, or secret-platform-issued credentials |
| web login | Ordinary WebAuthn sign-in with consumer-specific authorization |
| admin access | Separate administrator proof, scoped target approval and attributable command records |

## Read more

- [Identity foundation path](../stage-05-identity/procedures/freeipa.md)
- [Windows and AD support](../../reference/capabilities/09-identity/01-windows-integration.md)
- [Shared services model](../../reference/capabilities/02-organization/README.md)
- [Secret strategy](../../operations/03-cryptography/secret-handling.md)

## References

1. [FreeIPA OTP design and token workflows](https://www.freeipa.org/page/V4/OTP)
2. [Yubico PIV smart card overview](https://www.yubico.com/authentication-standards/smart-card/)
3. [YubiKey PIV Tool introduction](https://docs.yubico.com/software/yubikey/tools/pivtool/Introduction.html)
4. [Red Hat IdM smart-card authentication](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/8/html-single/managing_smart_card_authentication/managing_smart_card_authentication)
5. [Red Hat IdM SSH public key management](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/managing_idm_users_groups_hosts_and_access_control_rules/managing-public-ssh-keys-for-users-and-hosts)
6. [OpenSSH certificate key specification](https://www.openssh.org/specs.html)
7. [OpenSSH jump routing](https://man.openbsd.org/ssh_config#ProxyJump) and [trusted user CAs](https://man.openbsd.org/sshd_config#TrustedUserCAKeys)
8. [Keycloak WebAuthn policies and authentication flows](https://www.keycloak.org/docs/latest/server_admin/)
