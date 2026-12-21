# Enroll a managed Linux workstation

Use the [workstation play](../../../../shared/ansible/playbooks/workstation-fido2.yml)
for one AlmaLinux or Rocky Linux 10 GNOME workstation. It covers text console
`login` and the `gdm-password` conversation used for selected graphical login and
screen unlock. Confirm which PAM services the installed image actually calls.
This is the local credential in the [identity design](../../../reference/capabilities/09-identity/02-passwordless-access.md).
The play leaves SSH, federation, privileged accounts and disk unlock unchanged.

## Review the workstation

Decide how withdrawals will be confirmed **before first enrollment**.
For [independent receipts](../../../engineering/audit-receipts.md#prepare-the-withdrawal-writers),
set `workstation_fido2.audit` to the shared client profile with producer
`workstation`. Start on a clean workstation with the original PAM files.
Keep this profile on each run. Stage creates `/etc/homelab-fido2/audit/`
for the protected client files. Provision them privately and qualify the
witness and recovery path before relying on withdrawals.

1. Retain an independent tested recovery console and an authorized management session.
   Record the approved recovery owner, time limit and current service files.
   Withhold activation until every required ordinary UID has two tested registrations.
   **Every unmapped account will be denied on both selected services.**
2. Verify the vendor stacks and SELinux policy. The leading block owns the authentication
   decision. It uses [pam_faillock](https://man7.org/linux/man-pages/man8/pam_faillock.8.html)
   and terminates before any old password stack. Vendor account and session processing
   remains in place. Stop if other mandatory authentication checks would be skipped.
   Disable or independently restrict alternate entry points such as automatic login,
   smart cards, fingerprints, switchable GDM services and alternate lockers. Qualify
   keyring behavior independently. Never weaken SELinux to make enrollment work.
3. Use current approved RPMs from the site's software intake. The stage requires
   `pam-u2f` and `pamu2fcfg` 1.3.2 or newer and `pamtester`. A repository offering
   only 1.3.0 cannot satisfy this profile. See [Yubico's advisory](https://www.yubico.com/support/security-advisories/ysa-2025-01/).
   Resolve any global `/etc/security/pam_u2f.conf` before continuing. Check the
   [installed build's configuration path](https://developers.yubico.com/pam-u2f/)
   for overrides if the package uses a different default.

On the Linux controller, put the workstation in `workstation_fido2_hosts` in private
inventory. Save the complete selection in a private `workstation.yml` outside Git.
Use the stable FQDN and canonical unprivileged usernames. Omit `action` for review.

```yaml
workstation_fido2:
  host: client.example.test
  uids: [samplea]
```

Set the private inventory and policy paths. From the generated Shared repository,
rerun this command at each phase.

```bash
ANSIBLE_ROLES_PATH="$PWD/ansible/roles" \
  ansible-playbook -i "${inventory:?Set the private inventory path}" \
  ansible/playbooks/workstation-fido2.yml --limit client.example.test \
  -e "@${policy:?Set the private workstation.yml path}"
```

In the upstream checkout, run it from `shared/` with absolute private paths.

## Stage and test both keys

Set `action: stage` inside `workstation_fido2` and rerun. This installs the tooling
and an isolated test service. Neither selected login service changes. At the physical
workstation, verify the person and the two distinct PIN-configured, non-biometric
YubiKeys. Under supervision, run the following locally with root permissions.

```bash
/usr/local/sbin/workstation-fido2-enroll
```

For each UID present only its primary key, then remove it and repeat with the spare.
The [enrollment tool](https://developers.yubico.com/pam-u2f/Manuals/pamu2fcfg.1.html)
requests ES256 with PIN and presence under `pam://client.example.test` for this example.
The user enters any PIN locally. Never collect it. Distinct credentials alone cannot
prove distinct hardware. Record independent supervision and the printed SHA-256.
The root-only mapping in `/etc/homelab-fido2/` contains public registration material.
Serialize enrollment, testing and activation. Restart testing after any change.

Run this locally with root permissions for every UID with each key separately.
Verify PIN and touch, then
check denial with no key, another user's key and an unmapped account. Observe lockout
limits and avoid exhausting PIN retries. The test service shares the workstation's
[failure counters](https://man7.org/linux/man-pages/man5/faillock.conf.5.html).
Review how directory users are counted. After the negative tests, confirm both keys
still work without bypassing lockout. Stop on any unexpected decision.

```bash
pamtester homelab-fido2-test samplea authenticate
```

## Activate and recover

After review, add these fields under the existing `workstation_fido2` mapping,
replacing `action` and supplying the actual reviewed digest. The flags record operator
attestations. The role cannot perform the physical tests.

```yaml
  action: activate
  approval: activate client.example.test
  recovery_verified: true
  both_keys_verified: true
  alternate_routes_closed: true
  reviewed_sha256: "<64 lowercase hexadecimal characters>"
```

Rerun the play. For the audited selection, confirm both `login` and
`gdm-password` use `/etc/homelab-fido2/current/mapping`. The first
generation establishes the roster. Follow the
[withdrawal procedure](../../../operations/identity-withdrawal.md#suspend-workstation-sign-in)
for an exact removal. Preserve the active chain during recovery. The audited
role refuses in-place migration, rollback and re-enrollment.

For the original selection, the play verifies a separate root-only snapshot named by the approved
digest before selecting it. Later enrollment leaves the current snapshot intact.
Keep recovery open and check both keys, absence and refusal on
text login, graphical login and lock/unlock. Confirm no password fallback, no
privileged login, correct account restrictions and successful session startup.
Review authentication records without recording PINs. Check again after updates.

On any failure, including a partial two-service change, use the retained recovery
route and isolate the workstation. For the original selection only, set
`action: rollback`, `approval: rollback client.example.test` and
`recovery_verified: true`. Rerun and verify the original authentication paths.
If automation is unavailable, restore the reviewed service files from recovery and
verify ownership and SELinux labels. Rollback removes the two managed blocks and
retains packages, root-owned mappings and the isolated service. Account for these
in decommissioning. For replacement, enroll and approve the full roster again.
If a token is lost, immediately contain access and sessions under the
[withdrawal procedure](../../../operations/04-identity.md) before requalifying the workstation.
