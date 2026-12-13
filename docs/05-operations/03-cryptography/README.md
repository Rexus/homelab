# Cryptography operations

Maintain Cryptographic trust, signing custody and Secrets using the credential-owning
tier. Keep bootstrap and recovery credentials available independently of these services.

<a id="figure-cryptography-operations"></a>

![Software-backed trust and secret services](../../08-reference/diagrams/cryptography-operations.svg)

**IaC / Manual:** *Figure: The software issuer, FreeIPA CA VM pair and Kubernetes Vault occupy separate
`cryptography`, `identity` and `control_cluster` networks after their respective acceptance.
Offline root and recovery custody sit below the connected runtimes;
subordinate certificate transfers are manual ceremonies, not online network routes.*
Tier 0 owns the [foundation VM inputs](../../../tier-0/terraform/deployments/foundation/terraform.tfvars.example),
[issuer inputs](../../../tier-0/ansible/group_vars/issuer.yml.example) and
[issuer installer](../../../tier-0/ansible/playbooks/deployment/openxpki.yml);
the [FreeIPA procedure](../../03-deployment/stage-05-identity/procedures/freeipa.md) owns its separate CA.
[Control-application inputs](../../../tier-0/ansible/group_vars/control_applications.yml.example) and
[Vault values](../../../tier-0/ansible/roles/control_applications/templates/vault-values.yml.j2)
define the three servers and their persistence;
[control-node inputs](../../../tier-0/terraform/deployments/kubernetes/terraform.tfvars.example)
define the cluster's network attachment. Custody remains manual and independently recoverable.
This is the main-path reference selection; use the project's completion records for actual acceptance.
[Hardware custody](../../03-deployment/stage-02-trust/README.md#step-1-prepare-issuer-and-key-custody),
[VM Vault](../../03-deployment/stage-06-secrets/step-1b-vault-vm.md) and
[optional OpenBao signing](../../03-deployment/stage-06-secrets/step-11b-openbao.md) have separate selections.

<details>
<summary>SkyView design view</summary>

[![Offline root signing, infrastructure and directory issuers, and public-object handoffs](../../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)](../../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)

*Figure: ORCA, the connected issuers and public-object handoffs have separate ownership and custody. The software-backed operating selection adds exact network and Vault placement.*
In SkyView, open [HomelabOfflineCertificateAuthority.sysml](../../../architecture/models/trust/HomelabOfflineCertificateAuthority.sysml)
and select **Trust | Offline CA ceremony**.

</details>


Review the model-derived [offline CA ceremony](../../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg), [runtime trust path](../../../architecture/generated/service-access/HomelabRuntimeTrust.svg) and [Control application reference placement](../../../architecture/generated/control-services/ControlApplicationReference.svg) for their separate trust, publication and Vault roles.

**Design:** [Cryptography](../../08-reference/capabilities/08-cryptography/README.md),
[certificate authorities](../../08-reference/capabilities/08-cryptography/01-certificate-authority.md)
and [Secrets](../../08-reference/capabilities/08-cryptography/08-secrets.md).
**Install:** [Stage 2: Cryptographic trust](../../03-deployment/stage-02-trust/README.md)
and [Stage 6: Secrets](../../03-deployment/stage-06-secrets/README.md).

## Find the configuration

| Owner | Inputs and supported task |
| --- | --- |
| **Offline ceremony kit** | `templates/offline-root/orca.conf`: [ORCA signing, CRLs and recovery](offline-root.md) |
| **Tier 0, ceremony environment** | Public image/VM inputs: [Build, start and replace the ceremony runtime](../../03-deployment/stage-02-trust/procedures/ceremony-environment.md); [local CRL maintenance and shutdown](offline-root.md#refresh-and-publish-the-root-crl) |
| **`<prefix>-tier-0/`** | `ansible/group_vars/issuer.yml` and protected issuer inputs: [CA controls and renewal](certificate-authority.md) |
| **`<prefix>-tier-0/`**, software HSM | `ansible/group_vars/hsm_software.yml`, original serial/SPKI pins and private PIN custody: [SoftHSM path](../../03-deployment/stage-02-trust/step-1a-software-hsm.md) |
| **`<prefix>-tier-0/`** | `ansible/group_vars/hsm.yml`, provider/remoting inputs and original key records: [HSM operations](usb-hsm.md) |
| **`<prefix>-tier-0/`**, Kubernetes Vault | `ansible/group_vars/control_applications.yml`, selected Secret owner and original unseal custody: [cluster Vault](../../03-deployment/stage-06-secrets/procedures/vault-kubernetes.md) |
| **`<prefix>-tier-0/`**, VM Vault | `ansible/group_vars/vault.yml`, original inventory/state and protected API inputs: [VM audit/SSO reconciliation](../../03-deployment/stage-06-secrets/step-1b-vault-vm.md#step-4-configure-audit-and-sso) |
| **`<prefix>-tier-0/`**, optional signing environment | `ansible/group_vars/openbao_signing.yml`, `ansible/inventory/signing.yml` and independent state: [signing API reconciliation and recovery](../../03-deployment/stage-06-secrets/step-11b-openbao.md#5-register-original-hsm-keys-and-workload-clients) |
| Credential-owning tier | Secret locations, consumers and rotation authority: [credential handling](secret-handling.md) |
| Selected Ansible repository | Existing encrypted inputs and password custody: [Ansible Vault](ansible-vault.md) |

## Choose a task

| Question | Procedure |
| --- | --- |
| How is ORCA reopened, backed up or restored? | [Offline Root CA](offline-root.md) |
| How is its working disk unlocked with a YubiKey, or recovered without it? | [FIDO2 enrollment, unlock and passphrase recovery](../../03-deployment/stage-02-trust/procedures/orca-disk-unlock.md) |
| Where are CRLs served; how does publication survive maintenance? | [Root/issuer publication and availability](certificate-authority.md#where-are-root-and-issuer-crls-served) |
| Is the issuer healthy; how are certificates renewed or revoked? | [Certificate authority](certificate-authority.md) |
| How is an issuer recovered? | [Issuer recovery](issuer-recovery.md) |
| How are HSM replicas maintained or signing custody changed? | [USB HSM](usb-hsm.md), [Pico wrapped-key restore](picohsm-replica.md), [single-device expansion](usb-hsm.md#single-device-to-pool), [hardware migration](hardware-migration.md) |
| How are signing clients, PIN rotation and independent recovery checked? | [Signing API acceptance](../../03-deployment/stage-06-secrets/step-11b-openbao.md#6-accept-operation-and-independent-recovery); keep original key identity and snapshots separate from hardware backups |
| Which custody controls must remain in place? | [Security controls](security-controls.md) |
| How is a password, token or encrypted input rotated? | [Credential handling](secret-handling.md), [Ansible Vault](ansible-vault.md) |
| How are control-service copies scheduled and Vault snapshots authorized? | [Control backups](../06-resilience/backups/control-applications.md), [snapshot authentication](../06-resilience/recovery/vault-backup-auth.md) |
| How are Vault or NetBox restored? | [Vault recovery](../06-resilience/recovery/vault.md), [NetBox recovery](../06-resilience/recovery/netbox.md) |
| Where are Headlamp and independent monitoring checks? | [Control applications](../../03-deployment/stage-06-secrets/procedures/control-applications.md), [independent monitoring](../../03-deployment/stage-06-secrets/procedures/independent-monitoring.md) |
| How is the Proxmox API certificate trusted or rotated? | [Proxmox TLS](../01-hosting/proxmox-tls.md) |
| How is verified publication operated after trust exists? | [Software intake](../02-software-intake/verified-publication.md) |

Use the [CA acceptance matrix](certificate-authority.md#acceptance-evidence) and selected
stage's initialization, unseal and recovery checks before recording completion.
