# Stage 5: Identity

**Related:** [Architecture](../../reference/capabilities/09-identity/README.md) · [Operations](../../operations/04-identity.md)

Establish directory authority and federated service authentication. Ansible configures
FreeIPA on dedicated VMs; the accepted Tier 0 Kubernetes platform hosts the identity provider.

<a id="figure-directory-pair"></a>

## Expected outcome: directory authority

[![Identity Reference Deployment](../../../architecture/generated/control-services/IdentityReferenceDeployment.svg)](../../../architecture/generated/control-services/IdentityReferenceDeployment.svg)

**Design view:** FreeIPA directory members support the Control KaaS sign-in path.
The deployment figure below identifies the existing issuer on its own network. [SysML source](../../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml).
In SkyView, open [IdentityProductArchitecture.sysml](../../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity Reference Deployment**.


<a id="reference-expected-outcome-directory-authority"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":12,"rankSpacing":2,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":18}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph T0["Tier 0"]
    direction LR
    subgraph Identity["Identity Network / identity"]
      direction TB
      subgraph DirectoryPair["Directory Services"]
        direction TB
        Primary["idm-1<br/>FreeIPA primary"]
        Replica["idm-2<br/>FreeIPA replica"]
        Primary <-->|Replication| Replica
      end
    end
    subgraph Crypto["Cryptography Network / cryptography"]
      ExistingCA["ca-1<br/>Existing issuer / unchanged"]
    end
    Identity ~~~ Crypto
  end
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef replicas fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  class Primary,Replica,ExistingCA control
  class DirectoryPair replicas
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
  classDef zoneControl fill:#c9e0d5,stroke:#397366,color:#173f36
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  class Identity,Crypto network
```

**IaC:** *Figure: The dedicated FreeIPA primary and CA replica share directory authority outside Kubernetes; the
existing issuer stays in place.*
Tier 0 [foundation inputs](../../../tier-0/terraform/deployments/foundation/terraform.tfvars.example) and
[directory recipe](../../../tier-0/ansible/playbooks/deployment/identity-freeipa.yml).
Directory VMs may already be allocated by Stage 2; retain the existing CA and all state.

**Prerequisites:** accepted [Kubernetes platform](../stage-04-kubernetes/README.md),
approved compute/templates, certificate trust, software supply and independent credentials.
**Working repository:** `<prefix>-tier-0` (source: `tier-0/`).
**Automation:** the dedicated FreeIPA recipe and
[native Keycloak installer](procedures/keycloak.md) are supplied. Render, apply and
service acceptance are separate operations.
See [stage coverage](../../reference/implementation-support.md#stage-coverage) for
prerequisites, optional variants and live acceptance.
**Design:** [identity authority](../../reference/capabilities/09-identity/README.md) and
[cluster runtime](../../reference/capabilities/04-hosting/README.md).

The supplied API SSO rollout uses the **Terraform-owned Talos 1.13.x** reference from Stage 4.
An existing externally managed cluster needs its own qualified native SSO/recovery integration; the plan-based recipe
does not adopt it. Talos 1.14 remains outside this complete reference path until separately qualified.

> [!TIP]
> **Recovery and maintenance:**
> [Restore directory/CA identity](../../operations/06-resilience/recovery/freeipa-ca.md),
> [restore Keycloak](../../operations/06-resilience/recovery/keycloak.md), or
> [maintain access](../../operations/04-identity.md).

<a id="main-path"></a>

## Installation route

Follow the numbered actions. The first directory run creates a **pending CSR**; the second completes
the primary and replica after authorized offline signing. Keycloak/database installation follows once.

| Actions / choice | Continue when |
| --- | --- |
| [1a / 1b / 1c](#step-1-select-and-initialize-the-directory-path) | Fresh externally signed pair, accepted existing directory, or explicitly internally rooted pair |
| [2-11](#step-2-edit-the-existing-foundation-inputs) | Selected directory accepted; original issuer/state retained |
| [12-14](#step-12-select-the-existing-cluster-and-identity-provider-inputs) | Keycloak target, certificate/credential owner and backup method selected |
| [15-17a / 17b](#step-15-render-database-preparation) | Per-database NAS destination or qualified object/WAL path |
| [18-20](#step-18-render-the-completed-keycloak-selection) | Keycloak/federation installed and accepted |
| [21-23](#step-21-roll-out-kubernetes-api-human-sso) | Native API OIDC, real human access and independent recovery accepted |
| [24](#step-24-secure-the-identity-deployment) | Permanent access and recovery controls verified |

<a id="step-1-deploy-the-directory-pair"></a>

## Step 1: Select and initialize the directory path

For the [directory-pair figure](#figure-directory-pair), select one path before provisioning:

| Choice | Action |
| --- | --- |
| **1a: new external-CA pair, main** | Follow actions 2-11; use the separate root-signing pause |
| **1b: accepted existing directory** | Verify [LDAPS/schema, restricted reader, identity and recovery contracts](procedures/freeipa.md#existing-domains-and-alternatives); preserve its owner/realm and skip to action 12 |
| **1c: new internally rooted FreeIPA pair** | Follow actions 2-6, set `foundation_freeipa_ca_mode: internal`, then action 10; skip external CSR/signing actions 7-9 |

For **1a/1c**, run from **`<prefix>-tier-0/`**, using the issuer's existing environment/state:

```bash
bash scripts/init-local-files.sh --setup foundation
```

Keep the same `--env` on wrapper commands when a named environment was used. Missing local files are
created; existing selections and the accepted issuer remain unchanged.

## Step 2: Edit the existing foundation inputs

Edit **Tier 0** without removing the issuer or any other managed guest:

| File | Set |
| --- | --- |
| `terraform/deployments/foundation/terraform.tfvars` | Uncomment both `idm-1` / `idm-2` example objects in `vm_instances`; set approved EL image, unused VMIDs, live storage and independent placement; retain `ca-1` and other existing guests |
| `ansible/inventory/hosts.yml` | One `identity_primary`, `identity_replicas`; `identity.vars.platform_domain_role: authority`; retain `issuing_ca`; keep connected `root_ca` empty |
| `ansible/group_vars/all.yml` | Directory `platform_domain`, standalone/service `platform_internal_domain`, SSH account and hostname decoration |
| `ansible/group_vars/foundation.yml` | Complete existing `platform_host_ips`, adding both directory IPs; realm/domain, DNS and selected CA mode |
| `terraform/common.tfvars` | Applied `network_zones.identity` attachment or actual bridge/VLAN/subnet/gateway |

Provide stable forward/reverse DNS and independent bootstrap DNS/time before realm installation.
Fresh Stage 2 inputs allocate only the issuer. If an older local file already allocated the directory
pair, keep those existing entries; the plan below should retain them without replacement.
Fresh inventory declares the authority role. In retained inventory, add `platform_domain_role: authority`
under the existing `identity` group's `vars`, preserving its children. Directory hosts receive their
`platform_domain` FQDN while commissioning; other standalone hosts retain `platform_internal_domain`.
The [domain convention](../../conventions/service-dns.md#select-each-hosts-domain) owns this selection.

## Step 3: Provision only missing directory resources

Run from **`<prefix>-tier-0/`**:

```bash
bash scripts/deploy.sh foundation --terraform-only
```

Review the complete foundation plan, preserving `ca-1`, then enter `yes`. Preview adds `--plan-only`;
approved unattended provisioning adds `--auto-approve`. **Expected:** selected pair exists with the approved
OS and placement, without realm installation or changes to the existing issuer.

[![idm-1 and idm-2 with separate guest OS disks, vTPM state and the Directory network](../../../architecture/generated/control-services/IdentityGuestRealization.svg)](../../../architecture/generated/control-services/IdentityGuestRealization.svg)

**Design view:** *Figure: The Enterprise Linux FreeIPA primary and CA replica each own an OS disk and vTPM. Both attach to the same Directory authority network and use Proxmox and local disk providers. Verify the approved template, physical placement and datastore when commissioning.*
In SkyView, open [HomelabLogicalArchitecture.sysml](../../../architecture/model/HomelabLogicalArchitecture.sysml)
and select **Identity | Dedicated FreeIPA guests**.

## Step 4: Connect the new directory hosts to protected logging

For **`idm-1` and `idm-2`**, extend [the existing source-forwarding setup](../stage-03-logging/procedures/sources.md)
using `foundation.yml` as their setup map. Declare distinct producer identities and retain other streams.
Prepare keys/CSRs, authorize signing, update the existing receiver catalogue, then install forwarding from
the controller. No receiver disk/authority setup is repeated.

**Expected:** each host's real OS test event reaches protected intake before realm creation.
The FreeIPA recipe does not install the separate forwarding role; add actual directory/audit file streams
as those files appear.

## Step 5: Set the CA phase and bootstrap DNS

Edit **Tier 0 `ansible/group_vars/foundation.yml`**, preserving its complete IP map:

```yaml
baseline_disable_ipv6: false
foundation_freeipa_ca_mode: external
foundation_freeipa_external_phase: csr
foundation_freeipa_external_cert_files: []
```

For **1c**, set the mode to `internal` instead. FreeIPA requires the IPv6 localhost stack even with IPv4-only
routed networks. Set `foundation_freeipa_auto_forwarders: false` and actual `foundation_freeipa_dns_forwarders`
if the host resolver is not the approved bootstrap source. Keep `ipareplica_setup_ca: true` for the CA replica.
Do not depend only on the DNS service being created.

## Step 6: Load protected directory credentials

In the protected execution shell, run from **`<prefix>-tier-0/`**:

```bash
read -r -s -p 'FreeIPA Directory Manager password: ' FREEIPA_DM_PASSWORD; echo
read -r -s -p 'FreeIPA administrator password: ' FREEIPA_ADMIN_PASSWORD; echo
export FREEIPA_DM_PASSWORD FREEIPA_ADMIN_PASSWORD
```

Retain these exact values independently. Remove conflicting placeholder assignments from `.env.local`,
which the wrapper loads. Private Ansible-only secret overrides are also supported. **1c continues at action 10.**

## Step 7: Generate the pending identity CA request

For **1a**, run against the already allocated pair from **`<prefix>-tier-0/`**:

```bash
bash scripts/deploy.sh foundation --ansible-only
```

**Expected:** baseline and pending primary prepared; public request fetched to
`secrets/identity/<primary-fqdn>-ipa.csr`. Health acceptance and replica installation wait for the signed
chain. This identity-only recipe does not initialize or configure `ca-1`.

## Step 8: Sign the identity request offline

Verify the public request and use the authorized [root ceremony](../stage-02-trust/procedures/offline-root.md)
for the selected custody. Sign the sibling identity CA, not a TLS-server leaf through the infrastructure
issuer. Return public certificates only. Keep the primary's pending installation and private key;
do not regenerate its identity to retry a transfer.

## Step 9: Select completion with the approved chain

Verify the signed identity matches the pending CSR, subordinate constraints and independently accepted root.
Edit **Tier 0 `ansible/group_vars/foundation.yml`**:

```yaml
foundation_freeipa_external_phase: complete
foundation_freeipa_external_cert_files:
  - /REPLACE_WITH_ABSOLUTE_APPROVED_IDENTITY_CA_CERTIFICATE_PATH
  - /REPLACE_WITH_ABSOLUTE_PUBLIC_ROOT_OR_CHAIN_PATH
```

Retain the same hosts, realm, passwords and state. The native role transfers those public files.

## Step 10: Complete the primary and replica

For **1a** after signing, or **1c** with internal mode selected, run from **`<prefix>-tier-0/`**:

```bash
bash scripts/deploy.sh foundation --ansible-only
```

**Expected:** primary completed and checked before serial installation of the CA-enabled replica.
This is the intentional second phase for an externally signed directory, not another VM provisioning run.

## Step 11: Verify directory replication and recovery

Run from **`<prefix>-tier-0/`**:

```bash
bash scripts/deploy.sh foundation --recipe maintenance
```

Verify directory/DNS replication, certificate issuance on **both** hosts, the accepted identity CA chain
and loss/recovery of either host. Record independent credentials and recovery material before replacing
bootstrap dependencies. A passing daemon/API check alone is not CA replication acceptance.

<a id="step-2-deploy-identity-federation"></a>
<a id="step-4-deploy-identity-federation"></a>

## Step 12: Select the existing cluster and identity-provider inputs

<a id="figure-identity-federation"></a>

![Identity ingress, directory failover, IdP storage and offline custody](../../reference/diagrams/identity-operations.svg)

**IaC:** *Figure: Traefik routes HTTPS through `keycloak-http` to the IdP pods. State sits below the
IdP in its namespace. Keycloak tries the primary directory member, then its replica on connection
failure. Independent offline custody sits below connected services.*
[Editable figure](../../reference/diagrams/identity-operations.svg).
Tier 0 [control-application recipe](../../../tier-0/ansible/playbooks/deployment/control-applications.yml),
[product role](../../../tier-0/ansible/roles/control_applications) and
[example inputs](../../../tier-0/ansible/group_vars/control_applications.yml.example) own federation.
The directory comes from the [FreeIPA recipe](../../../tier-0/ansible/playbooks/deployment/identity-freeipa.yml).
CNPG and Traefik are accepted cluster prerequisites. The selected backup process supplies the offline
recovery set. The [backup realization](../../operations/06-resilience/backups/postgresql.md) shows
the file jobs and destinations. Object/WAL backups also require the Barman plugin.

Run from **`<prefix>-tier-0/`**, retaining Stage 4's existing kubeconfig:

```bash
cp -n ansible/group_vars/control_applications.yml.example ansible/group_vars/control_applications.yml
export KUBECONFIG="${KUBECONFIG:-$PWD/secrets/talos/kubeconfig}"
kubectl get nodes -o wide
```

**Expected:** the accepted Tier 0 nodes. Stop on another target. Fresh Terraform exports live at
`secrets/talos/kubeconfig`; an externally managed cluster keeps its original client path/owner.

## Step 13: Edit Keycloak and choose its backup method

For the [federation figure](#figure-identity-federation), edit **Tier 0 `ansible/group_vars/control_applications.yml`**:

| Input | Set |
| --- | --- |
| `control_applications_components` | `[keycloak]` only |
| `control_applications_kubeconfig`, `control_applications_context` | Accepted Tier 0 target |
| `control_applications_versions.keycloak`, `control_applications_hosts.keycloak` | Approved chart pin and stable HTTPS service name, matching certificate/issuer URLs |
| `control_applications_ldap_url`, `control_applications_ldap_users_dn`, `control_applications_ldap_groups_dn`, `control_applications_ldap_bind_dn` | Space-separated LDAPS member URLs in failover order, search bases and the restricted reader prepared in action 14 |
| `control_applications_keycloak_realm` | Selected federation realm; preserve an existing realm's identity |
| `control_applications_storage_class`, `control_applications_database_storage_class` | Qualified live block storage, not NAS backup storage |
| `control_applications_backup_mode` | **13a: `files`** for completed scheduled NAS sets, or **13b: `object`** for an existing qualified object/WAL service |
| `control_applications_backup_files_phase` | `prepare` for 13a; object mode does not use that commissioning phase |
| Platform/logging/storage/recovery acceptance inputs | Acknowledge only the actual accepted prerequisites |

Select the backup method before certificates/Secrets. **13b** requires the accepted Barman plugin, scoped
object credentials and destination contract, then skips actions 15-17a and rejoins at action 18.
Neither choice moves live database volumes to NAS or installs a storage gateway.

The [federation reference](procedures/keycloak.md) defines the read-only schema and TLS contract.
A friendly LDAP alias requires qualified listener/certificate/authentication support.

## Step 14: Supply private certificates and credentials

Choose **14a: installer-owned bootstrap Secrets**, or **14b: existing qualified Secret controller**.
For 14a, run from **`<prefix>-tier-0/`**:

```bash
cp -n ansible/group_vars/control_applications_secrets.yml.example ansible/group_vars/control_applications_secrets.yml
ansible-vault encrypt ansible/group_vars/control_applications_secrets.yml
ansible-vault edit ansible/group_vars/control_applications_secrets.yml
```

Set `control_applications_manage_secrets: true` in the encrypted input. Populate only selected Keycloak
namespace entries: bootstrap/database credentials, IdP HTTPS leaf/key/chain, LDAP trust, external DB server
and replication TLS, and the selected file-backup client or object/WAL credentials. Include the private
LDAP password and existing Keycloak API administration credentials.

Use the [exact namespace/key/certificate table](../stage-06-secrets/procedures/control-applications.md#secrets-and-certificates)
from the shared product reference. Client-auth profiles require qualified issuance; Stage 2's TLS-server-only
profile does not issue them. No CA private key or later Vault dependency belongs in bootstrap inputs.

For **14b**, retain `manage_secrets: false` and commission the same Secrets through that owner; omit only
the encrypted-file/password arguments from both render/apply commands below.

For the **new FreeIPA pair (1a/1c)**, prepare its bind-only reader from **`<prefix>-tier-0/`**:

```bash
cp -n ansible/group_vars/freeipa_ldap_reader.yml.example ansible/group_vars/freeipa_ldap_reader.yml
```

Edit **`ansible/group_vars/freeipa_ldap_reader.yml`**: enable the route, set the actual base DN,
primary's LDAPI socket and future password expiry. Keep its derived DN and protected password identical
to `control_applications_ldap_bind_dn` / `control_applications_ldap_bind_password`.
For 14b, store that same bind password in a private encrypted controller override; use its path in place
of `control_applications_secrets.yml` below. Run from **Tier 0**:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/deployment/freeipa-ldap-reader.yml \
  -e @ansible/group_vars/all.yml -e @ansible/group_vars/foundation.yml \
  -e @ansible/group_vars/control_applications.yml \
  -e @ansible/group_vars/control_applications_secrets.yml --ask-vault-pass \
  -e @ansible/group_vars/freeipa_ldap_reader.yml
```

**Expected:** a read-only system account on the installed primary, with no POSIX login or Kerberos
principal. Existing passwords are not reset. For **1b**, retain the qualified existing reader and skip
this account-bootstrap command. Both paths continue at action 15.

## Step 15: Render database preparation

For **13a: files**, retain `files` / `prepare`, with NAS identity fields empty and backup acceptance false.
Run from **`<prefix>-tier-0/`**:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, ansible/playbooks/deployment/control-applications.yml -e @ansible/group_vars/control_applications_secrets.yml --ask-vault-pass -e control_applications_action=render
```

Inspect **`secrets/control-applications/*-database-prepare.yml`** and Secret references. This selection
prepares the database only; no application, NAS marker or scheduled backup is installed yet.

## Step 16: Prepare the database

After review, run from **`<prefix>-tier-0/`**:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, ansible/playbooks/deployment/control-applications.yml -e @ansible/group_vars/control_applications_secrets.yml --ask-vault-pass -e control_applications_action=apply
```

**Expected:** `keycloak-db` Ready on live block claims; actual system identifier printed. Keycloak is not
installed yet. Retain this database for backup commissioning; do not repeat its initialization.

## Step 17: Commission the selected backup destination

### 17a: NAS file copies: main path

Have the NAS custodian supply the dedicated export, permissions and matching source marker under
[the NAS destination contract](../../operations/06-resilience/backups/postgresql.md#commission-the-nas).
The preparation command from action 16 is complete; keep that database and its reported identity.

In **Tier 0 `ansible/group_vars/control_applications.yml`**, set `control_applications_backup_files.keycloak`
with the actual `claim`, `volume_handle`, quoted `system_identifier`, random `marker` and five-field UTC
`schedule`. Select its `storage` route:

- **New backup claim:** set `storage.mode: static_nfs`, `storage.server`, `storage.share` and
  `storage.size` from that dedicated export. The accepted
  [NFS CSI driver](../stage-04-kubernetes/README.md#step-15-qualify-live-storage) must be installed.
  Actions 18-19 render/create only the retained backup PV and exact bound claim.
- **Accepted existing claim:** retain `storage: {mode: existing}` and its exact recorded handle;
  automation qualifies it without taking ownership.

After the destination contract is ready, set `control_applications_backup_files_accepted: true` and
`control_applications_backup_files_phase: backup`. Recovery ends at the last completed verified set,
not a selected time between sets. Continue at action 18.

### 17b: Object/WAL recovery: alternative

For **13b**, qualify the existing native endpoint/Barman plugin and the exact scoped Secret/destination
under the [object/WAL contract](../stage-06-secrets/procedures/control-applications.md#persistence-and-recovery).
Skip the NAS-only preparation and marker actions. Continue at action 18.

## Step 18: Render the completed Keycloak selection

Run from **`<prefix>-tier-0/`** with the selected backup inputs complete:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, ansible/playbooks/deployment/control-applications.yml -e @ansible/group_vars/control_applications_secrets.yml --ask-vault-pass -e control_applications_action=render
```

Inspect the completed database, selected backup, TLS, ingress and federation resources under
**`secrets/control-applications/`** before installation.

## Step 19: Install Keycloak and federation

Run from **`<prefix>-tier-0/`** with the same target, private inputs and selections:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, ansible/playbooks/deployment/control-applications.yml -e @ansible/group_vars/control_applications_secrets.yml --ask-vault-pass -e control_applications_action=apply
```

**Expected:** database/backup gates pass, Keycloak installed, realm and read-only FreeIPA federation configured.
Ansible apply has no second confirmation. CI supplies its protected Vault password/identity instead of
`--ask-vault-pass`, with approval before apply. Keep the independent bootstrap administrator and credentials
outside the IdP; recreating an empty realm/database is not recovery.

<a id="step-3-accept-identity-and-human-sso"></a>

## Step 20: Accept federation, audit and restoration

Verify exact HTTPS discovery issuer; allowed/denied/disabled identities and removed group membership;
authentication/admin events at protected intake; selected backup completion and a separate database restore
followed by a login. Test an application login with `idm-1` unavailable, restore it and verify directory
replication again. Also test IdP replica and IdP outage behavior.
The [federation acceptance table](procedures/keycloak.md#accept-and-recover) owns the detailed evidence contract.
Before the following exercises, [select the event sources](../stage-03-logging/procedures/sources.md#trust-and-identity-sources)
and [prepare the approved Linux producers](#prepare-the-linux-decision-markers).
Use the [access evidence view](../../operations/04-identity.md#where-is-the-protected-original-for-an-access-decision)
to identify the owner of each result.
Do not reinstall the IdP after these checks.

### Prepare the Linux decision markers

For each approved workstation, SSH issuer, verifier, withdrawal controller and
managed target, identify the OS where the command actually runs. Check that the
host has a persistent systemd journal and a qualified security stream. Keep
private or isolated controllers outside forwarding until explicitly admitted.
The [shared playbook](../../../shared/ansible/playbooks/identity-event.yml)
installs the local marker only. It leaves access policy, stream enrollment and
the receiver untouched. An absent marker leaves evidence incomplete.

In the private Ansible inventory, select the existing host in
`identity_event_hosts`. From the generated **Shared** repository, substitute
the approved inventory name and limit the run to that single host. Run once per OS.

```bash
producer='<approved-inventory-name>'
ANSIBLE_ROLES_PATH="$PWD/ansible/roles" \
  ansible-playbook -i "${inventory:?Set the private inventory path}" \
  ansible/playbooks/identity-event.yml --limit "$producer" \
  -e "{\"identity_event_approval\":\"stage $producer\"}"
```

Confirm that the actual service account can execute the installed adapter and
write to the journal. Keep the executable and its ancestor directories root-owned
and free of symlinks and group or other write access. For a supervised exercise
retain the boot ID, invocation process, time window
and expected decision privately. Look for `homelab-identity` in the local journal.
Use `HOMELAB_DECISION_PID` only as a hint to find the corresponding invocation.
Require a unique match to independent owner evidence. Preserve the exact
`MESSAGE` and its opaque event ID for [receiver comparison](../../engineering/operations-evidence.md#trust-and-identity-event-correlation).
Treat missing or ambiguous events as gaps, even if the command succeeded.

### 20a. Enroll the ordinary user and both keys

[![Personal and spare credentials feed the managed workstation and the selected browser client](../../../architecture/generated/control-services/HumanEnrollment.svg)](../../../architecture/generated/control-services/HumanEnrollment.svg)

**Design view:** *Figure: Each physical key has separate local and WebAuthn registrations.
Console login and graphical unlock share one protected mapping. The selected OIDC
client uses a dedicated browser flow under the existing realm policy.*
In SkyView, open [IdentityProductArchitecture.sysml](../../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | Workstation and WebAuthn enrollment**.

Start with an independently tested recovery path and the [approved person and device](../../reference/capabilities/09-identity/02-passwordless-access.md#enroll-a-person-and-an-endpoint).
Keep the operator's recovery session open. Match the ordinary UID to its immutable
directory identity and workstation. Never put a PIN, mapping or enrollment token in Git.

1. Follow [workstation enrollment](procedures/workstation-fido2.md). Stage both keys
   with the [Shared workstation play](../../../shared/ansible/playbooks/workstation-fido2.yml)
   and test the isolated PAM service before activation. Test login and unlock again
   with each key after activation. Keep the spare in separate custody.
2. Follow [Keycloak enrollment](procedures/keycloak-passwordless.md) for the same
   ordinary person. Review the shared realm policy and supervise both browser
   registrations. The [Tier 0 play](../../../tier-0/ansible/playbooks/deployment/identity-passwordless.yml)
   requires an existing client. For a new `kubernetes-cli`, defer client preparation
   and binding until [Step 22](#step-22-commission-human-cli-login-and-namespace-access).
   Keep the consumer closed to general use while commissioning it.
3. Before handover, demonstrate both registrations at each verifier. Check refusal
   of a different person's key, a password, missing user verification and
   unapproved privileged access. Compare issuer, client, account, recovery
   and retained sessions using the [enrollment acceptance checks](../../operations/04-identity.md#how-is-passwordless-access-accepted).
   Leave access unqualified if any step is pending. Local unlock cannot create
   a browser session or SSH certificate.

### 20b. Bind the workstation and issue SSH certificates

[![A device key remains on the workstation while the broker checks the ordinary session and grant before issuing listener certificates](../../../architecture/generated/control-services/WorkstationIssuance.svg)](../../../architecture/generated/control-services/WorkstationIssuance.svg)

**Design view:** *Figure: The workstation agent proves possession of the registered TPM key.
The broker checks the Keycloak session and current grant, consumes the challenge once
and uses its own signing agent. The public certificates return to the workstation.*
In SkyView, open [IdentityProductArchitecture.sysml](../../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | Workstation proof and SSH issuance**.

For managed SSH access, prepare a [local workstation key](procedures/workstation-ssh.md)
and verify its origin separately from the YubiKey sign-in. Follow the
[issuer procedure](procedures/ssh-issuer.md) for one audience at a time. Use
a dedicated passwordless SSH client and the same [listener selection](../../development/passwordless-ssh.md)
at both ends. Test direct entry to Tier 2 and separate jump and target credentials
for protected tiers. Keep independent access until both admission and refusal have
been demonstrated. Record [withdrawal and recovery](../../operations/04-identity.md#how-is-an-ssh-workstation-withdrawn).

### 20c. Authorize administrator actions on the target

[![A managed Linux target checks the admitted session and separate administrator approval before switching accounts or dispatching a diagnostic](../../../architecture/generated/control-services/AdministratorElevation.svg)](../../../architecture/generated/control-services/AdministratorElevation.svg)

**Design view:** *Figure: The target checks the original SSH session and the paired
administrator before accepting a switch. Each diagnostic has its own argument list.
An unrestricted request needs another approval.*
In SkyView, open [IdentityProductArchitecture.sysml](../../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml)
and select **Identity | Controlled administrator elevation**.

Follow [controlled elevation](procedures/administrator-elevation.md) only for people
with a host-specific assignment. Keep the independent recovery route open. Review
the PAM and sudoers candidates together with the existing access paths. Confirm
that a denied switch, altered command or expired approval leaves access closed.
The supplied profile keeps root shell execution disabled.

### 20d. Qualify withdrawal and recovery

Before granting production access, identify the owners and approved windows for
each route. Use dedicated test identities in a separately authorized exercise.
Follow [withdrawal and recovery](../../operations/identity-withdrawal.md) to check a
lost key, lost device, narrower grant, departure and authority outage. Demonstrate
active session termination, unaffected access and both recovery milestones.
Keep untested paths open in the handoff.

## Step 21: Roll out Kubernetes API human SSO

The API change is a separate **serial maintenance operation**, not part of installing Keycloak or Headlamp.
Use [the native API OIDC rollout](procedures/kubernetes-sso.md#preserve-the-authoritative-configuration) now:

| Edit / run | Required result |
| --- | --- |
| Existing `terraform/deployments/kubernetes/terraform.tfvars` | Append exactly one selected OIDC document; preserve every existing machine patch and original cluster secret |
| Private OIDC rollout inputs | Existing plan path, Talos client/context, retained X509 kubeconfig/context, issuer/CA and private output directory |
| `kubernetes-cluster.sh plan`, then `export-plan` | Review only expected complete machine-config changes |
| Dedicated `kubernetes_sso` render, then explicit serial apply | Native validation, one-node-at-a-time rollout and verified certificate recovery |
| Equality/dry-run gates, reviewed state commit and required no-op plan | Reconcile the same original state after the controlled rollout |

Follow that one maintenance procedure through its state-commit boundary, then continue at action 22.
Do not run a normal broad bootstrap apply or initialize replacement state to bypass its gates.
An externally owned cluster retains its own qualified native SSO integration; the supplied plan-based
recipe does not adopt it. Keep Headlamp acceptance false while API access is unqualified.

## Step 22: Commission human CLI login and namespace access

Once the public client exists, prepare and verify its [Keycloak passwordless binding](procedures/keycloak-passwordless.md)
before accepting the user authentication flow. Recheck the binding after each client apply.
Record the actual login method, alternative routes and expiry. The namespace test below covers application permissions.
It cannot qualify the workstation, administrator pairing or [SSH jump path](../../operations/04-identity.md#how-does-an-operator-reach-a-managed-host).

From **Tier 0 on a browser-capable authorized workstation**, complete the
[CLI client/RBAC procedure](procedures/kubernetes-cli-access.md). Its inputs are
`ansible/group_vars/kubernetes_human_access.yml`, an approved int128/kubelogin executable,
existing namespaces and independent realm-administration credentials.

The supplied `deployment/kubernetes-human-access.yml` renders the public client, namespace bindings and
human kubeconfig; its explicit `sso_human_action=apply` converges them. Test actual reader and unbound
identities, allowed namespace reads, denied writes/Secrets and denied other namespaces.
This does not install Headlamp or another realm.

For the [human access check](../../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml)
(`HL-VC-IDENTITY-ACCESS`), retain the tested principal, effective group and binding,
cluster, namespace, operation and observed decision. Keep tokens out of the record.
An authenticated refusal demonstrates a different boundary from a failed login.
Repeat the check under each consuming service's own policy when it is commissioned.

Use a disposable grant to [verify withdrawal](../../operations/04-identity.md#revoke-access)
within the owner's approved delay. Check fresh access, prior sessions and any retained
credentials. Verify that unrelated approved access still works. Removing a namespace
from the inputs leaves any existing `oidc-cli-viewers` binding to review at the API.

## Step 23: Accept API outage and independent recovery

Complete [API issuer/directory outage and recovery checks](procedures/kubernetes-sso.md#outage-and-recovery-acceptance)
using the commissioned human client and retained X509 identity. Record the cold-start single-node check,
private endpoint access and protected audit evidence. Preserve independent credentials before restricting
bootstrap access. The [service SSO gate](procedures/service-sso.md) is reused when later consumers install;
those services are not deployed in this stage.

For `HL-VC-IDENTITY-RECOVERY`, verify the authorized operation directly and through
the normal private endpoint while federation is unavailable. After restoration, retest
both the approved and withdrawn grants. Record service return and restored protection
against the same [recovery plan](../../../architecture/model/resilience/HomelabRecoveryRequirements.sysml).
For `HL-VAL-IDENTITY-ACCESS`, ask the service owner to judge whether the scope and
withdrawal delay meet the need. Ask the administrator to confirm that the recovery
route can be used without the failed sign-in service. Keep these decisions separate
from the technical results.

## Step 24: Secure the identity deployment

Complete the [common hardening checkpoint](../../operations/01-hosting/guest-hardening.md) for
directory hosts and the IdP runtime. Verify actual allowed/denied/group-removal behavior, scoped service
accounts, protected audit and independent directory/IdP/database recovery. Retain break-glass access
before restricting bootstrap privileges. Boot protection remains the selected host/node profile;
do not change it by recreating accepted directory state or rotating its CA implicitly.
Record the accepted controls with the identity handoff.

## Capability available

**Result:** accepted directory authority, federation and human API access, with independent recovery.
Record selected paths, backup/restore and live login/denial evidence in **`<prefix>-architecture/deployments.md`**,
then continue with [Stage 6: Secrets](../stage-06-secrets/README.md). Headlamp UI installation/acceptance follows there.
