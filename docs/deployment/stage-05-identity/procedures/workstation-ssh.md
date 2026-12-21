# Enroll a workstation for SSH

Start after [local sign-in](workstation-fido2.md) and [ordinary WebAuthn](keycloak-passwordless.md)
have been qualified. The YubiKey authenticates the person. A separate P-256 key
generated on the workstation TPM identifies the device. Both approvals must be
current. The [Shared play](../../../../shared/ansible/playbooks/workstation-ssh.yml)
stages public tools on one AlmaLinux or Rocky Linux 10 x86-64 workstation.
It leaves accounts, listeners, TPM ownership and sign-in policy unchanged.

## 1. Stage the tools

Use the existing private `workstation_fido2_hosts` inventory. From the generated
Shared repository or upstream `shared/`, set `inventory` and `policy` to absolute
private paths. Start with this policy and the approved FQDN.

```yaml
workstation_ssh:
  host: client.example.test
```

```bash
ANSIBLE_ROLES_PATH="$PWD/ansible/roles" \
  ansible-playbook -i "${inventory:?Set the private inventory path}" \
  ansible/playbooks/workstation-ssh.yml --limit client.example.test \
  -e "@${policy:?Set the private SSH policy path}"
```

Review checks the platform and kernel TPM interface. Verify approved device
inventory, hardware TPM identity, firmware and boot state independently. Confirm
that the local user can access `/dev/tpmrm0` under the site's access and SELinux
policy. Stop on a simulator, unapproved device or failed check. Retain recovery
access. Add `action: stage` and `approval: stage client.example.test` under
`workstation_ssh` and repeat to install the tools from approved repositories.

## 2. Generate one device key

Work at the physical workstation as the ordinary user. Use a private local home,
synchronized clocks and a trusted console. Keep both token PINs out of files,
arguments, environment variables and logs. The designated custodian sets the
security officer PIN. The user sets a separate TPM token PIN. This profile
requires an additional local prompt when loading the agent. Never reuse or
cache the YubiKey PIN.

For **first enrollment only**, verify `~/.ssh` is a private user-owned directory,
creating it with mode `0700` if absent. Stop on an existing store or key and
review the previous enrollment first. In a Bash session run the following [1].

```bash
umask 077
export TPM2_PKCS11_STORE="$HOME/.ssh/human-access/tpm"
export TPM2_PKCS11_TCTI=device:/dev/tpmrm0
module=$(realpath -e /usr/lib64/pkcs11/libtpm2_pkcs11.so)
mkdir -m 700 "$HOME/.ssh/human-access" && mkdir -m 700 "$TPM2_PKCS11_STORE" &&
  pkcs11-tool --module "$module" --list-token-slots
```

**Initialization can destroy existing token contents.** Proceed only after the
custodian confirms the new empty store and identifies its uninitialized slot.
Set `slot` to that exact slot ID. Stop after any failed command. Use the
interactive prompts and verify the resulting token before generating the key [2].

```bash
pkcs11-tool --module "$module" --slot "${slot:?Select the verified empty slot}" --init-token --label homelab-ssh
pkcs11-tool --module "$module" --token-label homelab-ssh --login --login-type so --init-pin
pkcs11-tool --module "$module" --token-label homelab-ssh --login --list-objects
workstation-ssh-proof --provision --uid samplea --device client.example.test
pkcs11-tool --module "$module" --token-label homelab-ssh --login --list-objects
ssh-keygen -lf "$HOME/.ssh/human-access/device.pub"
```

The [local helper](../../../../shared/ansible/roles/workstation_ssh/files/workstation-ssh-proof.py)
selects the system TPM provider, requests a signing key and exports a single
public key. It refuses to overwrite an existing `device.pub`. A partial run
may leave a generated key on the token. Inspect inventory before retrying.
Never import a software key.

Before granting enrollment, have a trusted operator correlate the independently
verified workstation and TPM identity with the key's creation, non-exportability
and fingerprint. Check the key was generated locally and is marked sensitive
and never extractable. Require the site's trusted TPM evidence for this exact
public key, including `fixedTPM`, `fixedParent` and `sensitiveDataOrigin` set [4].
Reject missing or mismatched evidence. The helper does not
perform remote attestation. Transfer only the public key and approved enrollment
references over the protected issuer channel. A valid signature alone cannot
prove that a TPM created or retained the key.

## 3. Prove possession

Use a private local agent restricted to the approved provider [3]. Re-export
the store, device and module settings from Step 2 for subsequent sessions.
Start a dedicated shell and close it after use. Verify that only the approved
fingerprint is available. If activation or verification fails, stop.

```bash
export module
ssh-agent -P "$module" bash
```

Inside that shell, use the TPM token PIN locally and confirm the key.

```bash
umask 077
ssh-add -s "$module"
ssh-add -l
```

Request a challenge through the authenticated issuer channel for the ordinary
Keycloak session. Receive the **exact bytes** as a private user-owned file
in a dedicated private directory. Use the approved issuer, account, immutable
subject, workstation and audience from independent records. These are examples.

```bash
person=(--uid samplea --subject person-id --device client.example.test)
authority=(--issuer https://id.example.test/realms/platform --audience tier1)
workstation-ssh-proof enroll.json --purpose enroll "${person[@]}" "${authority[@]}"
```

Compare the displayed identity, key fingerprint, purpose, tier and expiry with
the intended request. Type `enroll` only if they match. Return `enroll.json.sig`
to the issuer for this nonce. Repeat for each separately approved audience.
The [OpenSSH proof](https://man.openbsd.org/ssh-keygen) uses namespace
`homelab-ssh-v1` and expires with the challenge, at most 120 seconds.
Never send a PIN or forward the agent. After approved registration, request a
**new** challenge for issuance and review the exact target and jump.

```bash
workstation-ssh-proof issue.json --purpose issue "${person[@]}" "${authority[@]}" --target beta --jump jump1
```

Use the correct tier-specific jump for Tier 0 or 1. Omit `--jump` for direct
Tier 2. Return `issue.json.sig` to the same issuer. A timeout, mismatch or
retry requires a new challenge. The issuer enforces one use and current grants.

## 4. Check delivery and close access

Follow the [listener review](../../../development/passwordless-ssh.md) for the
exact principal, source, extensions, host pinning and route. Receive each public
certificate through the authenticated issuer channel. Inspect it with
`ssh-keygen -Lf` and compare the CA fingerprint to the independently pinned
audience CA, the device key fingerprint, serial, user type, sole principal,
approved validity and source address. Require only port forwarding for the jump
and only a PTY for the target. Inspection does not prove listener acceptance.

Place each approved certificate in the private user-owned directory
`~/.ssh/human-access/<audience>/` as `<listener>-cert.pub` with mode `0600`.
For the example, use `tier1/jump1-cert.pub` and `tier1/beta-cert.pub`.
Verify each selected alias with `ssh -G` before an authorized admission test.
Test refusal for the wrong device, wrong listener, replay and expiry.
Remove the provider with `ssh-add -e "$module"` and exit the dedicated agent
shell when done. Confirm the socket closes. Do not leave an unlocked agent
accessible after screen lock, logout or device withdrawal.

On loss or failed verification, suspend new issuance, revoke outstanding
certificates, close active sessions and follow [Identity operations](../../../operations/04-identity.md).
Replacing a workstation or TPM requires a new enrollment and fresh approvals.
Return to [Stage 5](../README.md) with the independent review and acceptance results.

## References

1. [TPM2 PKCS#11 store initialization](https://github.com/tpm2-software/tpm2-pkcs11/blob/master/docs/INITIALIZING.md)
2. [OpenSC token and key operations](https://manpages.debian.org/testing/opensc/pkcs11-tool.1.en.html)
3. [TPM2 PKCS#11 and SSH](https://github.com/tpm2-software/tpm2-pkcs11/blob/master/docs/SSH.md),
   [OpenSSH agent](https://man.openbsd.org/ssh-agent) and [provider loading](https://man.openbsd.org/ssh-add)
4. [TCG TPM 2.0 keys for device identity and attestation](https://medias.cdn.trustedcomputinggroup.org/production/TPM_2_0_Keys_for_Device_Identity_and_Attestation_v1_10r9_pub_cc6dfc7b0c.pdf#page=16)
