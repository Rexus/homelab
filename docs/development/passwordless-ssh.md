# Review a passwordless SSH route

Use the [Shared renderer](../../shared/ansible/playbooks/render-human-ssh.yml) to inspect
the OpenSSH listener and principal bindings proposed for one audience. It runs only on the
Linux controller, creates a fresh private review directory and exits. It never installs
a configuration, issues a certificate, creates an account or changes a firewall.

The [identity requirements](../../architecture/model/platform-services/identity/IdentityRequirements.sysml)
separate human access from automation, temporary access and independent recovery.
Keep [linux-host-v1](../operations/01-hosting/linux-security.md) on its own supported hosts.
It owns the full SSH configuration and disables the forwarding a jump needs.

## Render one audience

Start in the upstream checkout with the [control-node tools](../reference/control-node-tooling.md),
including Ansible, `ansible.utils` and `netaddr`. Save this synthetic example as
`human-ssh.yml` in a private working directory outside the checkout. Use trusted
Ansible input files and keep keys, credentials and live inventories out of the example.

```yaml
human_ssh:
  render: true
  audience: tier1
  management_cidr: 10.27.1.0/24
  jump: {name: jump1, address: 10.27.1.2}
  targets:
    - {name: alpha, address: 10.27.1.10}
    - {name: beta, address: 10.27.1.11}
  grants:
    - {uid: samplea, workstation: 192.0.2.10, targets: [alpha, beta]}
    - {uid: sampleb, workstation: 192.0.2.11, targets: [beta]}
```

```bash
read -r -p 'Absolute path to the reviewed human-ssh.yml: ' policy
ANSIBLE_ROLES_PATH="$PWD/shared/ansible/roles" \
  ansible-playbook -i localhost, shared/ansible/playbooks/render-human-ssh.yml \
  -e "@${policy:?Select the trusted review file}"
```

Inspect the directory printed after a successful run. Each host has a complete
`sshd_config` and one `principals/<uid>` file per granted person. Treat incomplete
output as failed. The private file modes protect the controller review. Installation
requires independently checked ownership, read access and SELinux policy at the destination.

Each `clients.d/<uid>.conf` selects that person's aliases, user, jump and separate
certificate paths. For example, inspect the effective route for `sampleb` using
[ssh -G](https://man.openbsd.org/ssh#G) in the review directory. This prints the
client configuration without connecting.

```bash
ssh -G -F clients.d/sampleb.conf tier1-jump1
ssh -G -F clients.d/sampleb.conf tier1-beta
```

Expect the ordinary user on both, a direct jump connection and `proxyjump tier1-jump1`
only on the target. The target resolves to the literal approved IPv4 address. The
user's file contains no `tier1-alpha` selection. Aliases are a convenience. Enforce
actual refusals at the issuer, network and listeners. Review this as a dedicated
client file, since its `Host *` defaults affect every destination using that file.

Independently verify and pin each alias's host key. The
[IdentityFile](https://man.openbsd.org/ssh_config#IdentityFile) names the workstation's
public key. A local agent with access to the matching TPM-backed private key must
support each certificate. Keep forwarding off. The issuer supplies separate short-lived
public certificates for the selected listeners under `~/.ssh/human-access/<audience>/`.
The renderer creates no keys, certificates, trust anchors or agent configuration.
Use the same private selection as input to the [controller issuer](../deployment/stage-05-identity/procedures/ssh-issuer.md).
The [workstation procedure](../deployment/stage-05-identity/procedures/workstation-ssh.md)
keeps the device key in the TPM. A separate local token activation prompt may be
required when loading its agent. The YubiKey PIN stays independent.

| Audience | Required source and route |
| --- | --- |
| `tier0` | Enrolled workstation → dedicated Tier 0 jump → selected Tier 0 target |
| `tier1` | Enrolled workstation → dedicated Tier 1 jump → selected Tier 1 target |
| `tier2` | Enrolled workstation → selected Tier 2 target. Omit `jump`. |

Use a separate selection for each audience. This reference supports one private IPv4
management subnet per selection and one exact workstation address per UID. Confirm
network ownership, enrollment and address integrity separately. The renderer cannot
detect an administrator assigning the same host to different input files.

## Check the result

The [issuer integration tests](../../tests/test_ssh_issuer.py) run the local
proof helper and CLI against a disposable TLS introspection endpoint. The
[OpenSSH tests](../../tests/test_ssh_crypto.py) inspect real certificates signed by
an isolated temporary agent. Real TPM custody, identity claims and network access
need separate evidence. Follow the [Keycloak AMR configuration](https://www.keycloak.org/docs/latest/server_admin/)
and [OpenSSH certificate options](https://man.openbsd.org/ssh-keygen#CERTIFICATES).

```bash
PYTHONPATH=tests python3 -m unittest -v test_ssh_issuer test_ssh_crypto test_tier_workstation_ssh
```

- For `sampleb`, the Tier 1 jump accepts the source `192.0.2.11` and permits only
  `10.27.1.11:22`. Its shell and subsystem session limit is zero. The target accepts
  connections only from `10.27.1.2`, independently verifies the user certificate and
  disables forwarding. Use the literal permitted IP as the destination of
  [ProxyJump](https://man.openbsd.org/ssh_config#ProxyJump). Configure host identity
  verification for both hops. The client keeps its signing key locally.
- The jump requires `sampleb@tier1:jump:jump1` and the target requires
  `sampleb@tier1:target:beta`. `alpha` has no binding for this UID.
  [OpenSSH principal matching](https://man.openbsd.org/sshd_config#AuthorizedPrincipalsFile)
  accepts a matching principal in the certificate. The issuing service must restrict each
  certificate to the approved principal and lifetime. For a jump, grant only the needed
  forwarding extension. Preserve the target's independent user authentication.
- This profile accepts OpenSSH ECDSA P-256 user certificates. The issuer must verify
  the enrolled non-exportable workstation key, current IdP authentication with YubiKey
  user presence and verification, the account and its target grant. The SSH daemon
  cannot establish these facts from the certificate algorithm. Reject stale, revoked or
  unavailable proof. Qualify loss of the primary token and use of the separately enrolled spare.
- Provision the correct public user CA and fresh OpenSSH key revocation list (KRL) under
  `/etc/ssh/human-access/<audience>/`. The [listener template](../../shared/ansible/roles/human_ssh/templates/sshd_config.j2)
  requires `user-ca.pub` and `revoked.krl`. [RevokedKeys](https://man.openbsd.org/sshd_config#RevokedKeys)
  blocks public-key authentication when unreadable. Check KRL freshness and withdrawal
  independently, including closing existing sessions and removing obsolete bindings.
- Verify ordinary accounts have no administrative privileges. Deny direct root and
  `<uid>_adm` SSH login. Continue at the [target elevation procedure](../deployment/stage-05-identity/procedures/administrator-elevation.md)
  with evidence of the original UID, admitted device, route, target and audit session.
  Keep the decision signer separate from the SSH user CA. The relay never receives
  a switch or command permit. Qualify actual account enforcement, protected logging,
  withdrawal and recovery separately.

## Check a withdrawn SSH route

Follow [identity withdrawal](../operations/identity-withdrawal.md) for each affected
issuer, listener, relay and target. Correlate the admitted subject, device key,
audience and certificate serial with the original login. Verify that fresh entry,
renewal and use of prior credentials fail. Keep the relay and target observations
separate, even when both were reached with one client command.

The [session tool](../../shared/ansible/roles/host_elevation/files/terminate_session.py)
checks one reviewed remote SSH login against the boot, audit session, logind ID,
leader and start time. It checks session inventory, cgroup and remaining processes
after termination. A failed lookup cannot establish closure.
Verify unaffected access, delegated tunnels and application sessions independently.
The [isolated tests](../../tests/test_terminate_session.py) cover changed identities,
an expired SSH admission, a late result and surviving processes without operating
on live sessions.

## Run the offline regression tests

Use a Linux controller with the same dependencies, `ssh`, `ssh-keygen` and OpenSSH Server
on the selected Enterprise Linux 10 reference. Set `HOST_SECURITY_SSHD` to an absolute
path if the test executable is outside `PATH`.

```bash
PYTHONPATH=tests python3 -m unittest -v test_tier_human_ssh
```

The [tests](../../tests/test_tier_human_ssh.py) render synthetic selections, check
refusals, inspect the effective client aliases and use [sshd -T](https://man.openbsd.org/sshd#T)
with a disposable host key.
Confirm all four tests ran. No daemon is started. Actual SSH admission, forwarding,
MFA, privilege changes and revocation require separate authorized qualification.
