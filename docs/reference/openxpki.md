# OpenXPKI runtime inputs

Tier 0 owns the issuer host, configuration, database and signing authority.
The [deployment guide](../deployment/stage-02-trust/procedures/issuer.md) owns execution;
the [CA design](capabilities/08-cryptography/01-certificate-authority.md) owns trust boundaries.

## Contents

- [Local inputs](#local-inputs)
- [Preparation and portal TLS](#preparation-and-portal-tls)
- [Storage](#storage)
- [Production configuration bundle](#production-configuration-bundle)
- [Select independent issuer receipts](#select-independent-issuer-receipts)
- [Reconciliation and activation](#reconciliation-and-activation)
- [References](#references)

## Local inputs

Source: Tier 0 [issuer.yml.example](../../tier-0/ansible/group_vars/issuer.yml.example).
Pass its ignored local copy explicitly with `--ansible-vars`; sibling `group_vars`
files are not automatically discovered by every inventory/playbook combination.

| Input | Contract |
| --- | --- |
| `openxpki_deployment_id` | Stable local identity for this runtime installation |
| `openxpki_configuration_src`, `openxpki_configuration_sha256` | Absolute controller archive path and independently reviewed SHA-256 |
| `openxpki_package_versions` | Exact versions for `libopenxpki-perl`, `openxpki-cgi-session-driver`, `openxpki-i18n`; matched to configuration/schema |
| `openxpki_repository_key_sha256` | Independently verified signing-key checksum; HTTPS and APT signature checks remain enabled |
| `openxpki_data_device`, `openxpki_data_mount` | Dedicated guest block device and data root; defaults `/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1` and `/srv/openxpki` |
| `openxpki_data_fstype`, `openxpki_data_label` | New filesystem type/label; defaults `xfs` / `openxpki`. Select `ext4` explicitly for existing ext4 storage |
| `openxpki_data_uuid` | Optional UUID pin; empty for a new disk. A missing pinned volume is never replaced or formatted |
| `openxpki_min_free_mb` | Minimum available data capacity; defaults 2048 MiB |
| `openxpki_admin_networks` | IPv4 CIDRs allowed to use the authenticated TLS portal |
| `openxpki_publication_networks` | Consumer CIDRs allowed to fetch public certificate/CRL objects |
| `openxpki_portal_fqdn` | Administrative HTTPS name, covered by the portal certificate |
| `openxpki_publication_fqdn` | Optional additional read-only HTTP alias; defaults to the portal name for existing inputs. Fresh examples select `pki.<internal-domain>` |
| `openxpki_realm` | Single production realm name in the supplied bundle |
| `openxpki_initialize_database` | Explicit one-time permission to import schemas into an empty database |
| `openxpki_activate_runtime` | Explicit permission to enable the signing services after signer/custody preparation; token import follows |
| `openxpki_issuer_fingerprint` | Independently recorded colon-separated SHA-256 fingerprint of the public issuer certificate |
| `openxpki_required_state_paths` | Existing files/directories beneath the data mount required by the signer and DataVault |
| `openxpki_restore_source_directory` | Optional protected controller directory containing the verified decrypted recovery set; empty retains an already staged guest set |

| Controller environment variable | Purpose |
| --- | --- |
| `OPENXPKI_DATABASE_PASSWORD` | Local backend database password, at least 32 characters |
| `OPENXPKI_SESSION_PASSWORD` | Separate frontend-session database password, at least 32 characters |
| `OPENXPKI_SESSION_SECRET` | Stable frontend session encryption secret, at least 32 characters |
| `OPENXPKI_TLS_CERT_FILE` | Portal full chain with the portal DNS SAN |
| `OPENXPKI_TLS_KEY_FILE` | Matching independently prepared private key |

Secret-only encrypted overrides are supported during Ansible-only execution.

The native Apache HTTP listener serves only `/download/`. The optional publication alias does not
add another server, expose the portal over HTTP or require a new HTTPS certificate. Keep
`ORCA_PUBLICATION_URL` and the issuer policy's `openxpki_bundle_publication_url` aligned with the
selected stable public-object route. Existing certificate URLs and the original root policy remain
validity contracts; adding an alias does not rewrite them. Independent publication replicas and
their health-checked endpoint are a separate integration, not an installed HA feature.
Do not put these secrets, configuration archives, private keys or CA state in Git.

The [application recovery guide](../operations/03-cryptography/issuer-recovery.md) covers software
and original-provider PKCS#11 backups. New manifests record the backend and exact hardware key URI;
legacy software manifests remain accepted. Device-key recovery stays separate. A different hardware
serial requires an explicit configuration migration; PIN rotation is a separate qualified operation.

`deployment/openxpki-pkcs11-migrate.yml` supplies the bounded
[same-key provider transition](../operations/03-cryptography/hardware-migration.md#same-key-provider-rebind).
It permits only the reviewed key locator/native engine changes, preserving the application PIN,
other secrets, package/schema set and latest history. Prepare leaves writers stopped for independent
backup acceptance; apply and rollback retain explicit commit/resume boundaries and durable failure guards.

## Preparation and portal TLS

For a fresh issuer, [Stage 2 Step 8](../deployment/stage-02-trust/README.md#step-8-prepare-runtime-credentials-and-tls)
uses `deployment/openxpki-repository.yml` to prepare the pinned-key APT source and report native
package candidates before application installation. It does not initialize the database or a signer.
`deployment/openxpki-portal-request.yml` later creates only a public CSR from the existing
controller-held portal key; the normal requester/approver workflow and issuer reconciliation own
issuance and certificate installation.

## Storage

Normal installation prepares the attached disk before installing MariaDB. Tier 0's
[storage recipe](../../tier-0/ansible/roles/openxpki/tasks/storage.yml) calls Shared's
[data-volume role](../../shared/ansible/roles/data_volume/tasks/main.yml), then creates the
guarded database bind with the native mount module. [3] The configured device is formatted only
when undeclared and signature-free. Compatible filesystems retain their UUID and can grow after
the attached capacity is increased. Encryption remains a separately prepared storage property.

| Path | Ownership and recovery content |
| --- | --- |
| `/srv/openxpki` | Dedicated filesystem, mounted persistently by UUID with the configured free-space reserve |
| `/srv/openxpki/mysql` → `/var/lib/mysql` | Installer-created persistent bind, restricted with `nodev,nosuid,noexec`; existing database ownership/mode is retained |
| `/srv/openxpki/configuration/<sha256>` | Reviewed production configuration and matched schema artifacts |
| `/srv/openxpki/keys/` | Separately prepared signer/provider/DataVault material; never generated by reconciliation |
| `/srv/openxpki/identity/issuer.pem` | Approved public issuer certificate, checked before activation |
| `/srv/openxpki/public/` | Public certificates and CRLs only; never private keys, database exports or configuration |
| `deployment.json`, `schema-initialized` | Runtime binding and schema-completion receipt; restore with the application set |

The installer checks credentials and the approved configuration archive before storage preparation,
and records the immutable deployment binding before packages can initialize database state.
It never moves or hides an existing root-disk database. Linked targets, nonempty unmounted targets,
foreign/duplicate mounts, unreadable or malformed fstab, and unregistered database files stop the run.
These cases require explicit migration or recovery rather than clearing a directory or a receipt.

`openxpki_effective_data_uuid` is a runtime fact, not another input. Installation receives it from
Shared's verified result. Backup, restore and signer-bootstrap preflights are read-only: they use
the explicit UUID pin or the persisted `UUID=` declaration and require both mounts already present.
An empty optional pin therefore does not disable identity verification. Keep an existing pin and the
actual filesystem selection; do not clear a pin to adopt a replacement disk.

Service drop-ins require the data and database mounts. Losing them stops the
dependent units instead of allowing an empty OS-directory database at the next boot.
An application-consistent database backup and independent key recovery remain
necessary; copying a live data directory is not a qualified CA backup.

## Production configuration bundle

The [Stage 2 policy builder](../deployment/stage-02-trust/README.md#step-4-prepare-the-private-policy)
supplies a pinned native policy starting point for a software signer or an explicitly selected
original PKCS#11 key. Its input example defines
suffixes, independent password-hash identities and publication URLs. Review and
qualify the resulting artifact with the selected package/schema combination.
Set `openxpki_managed_cli: true` for this bundle's private administrative key
and CRL timer; keep it false for externally supplied bundles with their own
qualified CLI/scheduling arrangements.

| Builder signer input | Contract |
| --- | --- |
| `openxpki_bundle_signer_backend` | `software` by default; select `pkcs11` for the original hardware key |
| `openxpki_bundle_pkcs11_key_uri` | Credential-free URI with exact token `serial`, original key `id` and `type=private` |
| `openxpki_bundle_pkcs11_library`, `openxpki_bundle_pkcs11_engine_library` | Absolute module/engine paths on the Debian issuer, not the controller |
| `HSM_ISSUER_PIN` | Changed runtime PIN for the PKCS#11 profile; the private artifact contains it and requires secret custody |

The DataVault master secret remains independent in both profiles. Building an artifact neither creates
nor imports a hardware key, activates the issuer or replaces an existing immutable deployment binding.

Use a reviewed production configuration derived from the matched upstream
[configuration repository][1], not its unmodified demonstration realm. The archive
contains these paths at its root, with all imports/symlinks resolved within the bundle:

| Archive path | Required content |
| --- | --- |
| `config.d/system/` | Native backend settings, exactly the selected production realm, protected CLI and logging configuration |
| `config.d/realm/<realm>/` | Complete crypto/provider settings, independent local authentication, roles/ACLs, workflows and restrictive leaf profiles |
| `client.d/` | Matching current frontend/service configuration, Unix sockets and independent local authentication |
| `log.conf` | Product logging configuration; add its actual journal/file outputs to [Tier 0 security streams](../deployment/stage-03-logging/procedures/sources.md#3-extend-coverage), then verify CA events on the already-tested Stage 3 path |
| `schemas/backend.sql`, `schemas/frontend.sql` | Unmodified MariaDB schemas from the same approved configuration/package combination |

The role supplies only backend database credentials and frontend database/session
settings as native YAML overlays. Other policy remains project-owned. Configuration
must use `/run/openxpkid/openxpkid.sock` and `/run/openxpki-clientd/openxpki-clientd.sock`,
publish certificates/CRLs beneath the data mount's `public/` directory, and reference
separately prepared signing state. Preserve OpenXPKI's DataVault secret/token with
the database; it is not supplied by HashiCorp Vault. [1]

Remove demo realms, test accounts, anonymous portal login, wildcard certificate
authentication, example subjects/URLs and CA-capable ordinary enrollment profiles.
The initial role enforces exactly one non-demo realm, `LocalPassword` and private
`System` handlers, and `LocalPassword`/`_System` stacks. Additional authentication
methods require a separate qualified configuration change.
Qualify requester/approver separation and denied requests before real issuance.
This is a required policy review, not a claim that YAML parsing proves security.

Package the reviewed tree as a gzip tar archive on the controller, record its SHA-256,
and retain an encrypted offline recovery copy. It contains secrets even though the
database/session overlays are supplied separately. `sampleconfig.sh` is not executed.
The complete reviewed realm/policy bundle must be supplied; policy is not inferred
from inventory or downloaded from a moving upstream branch during deployment.

The software builder additionally includes secret `cli.pem` at archive root.
It is copied to protected signing storage only when managed CLI is explicitly enabled.
Treat it as a privileged custody credential, not a leaf or portal account.

## Select independent issuer receipts

Select this profile for a **new audited realm**. Use both the reviewed workflow
bundle and the matching database extension. Leave the issuer inactive until the
independent authority can accept the first transaction using separately retained
trust material. A separate local policy without this selection cannot satisfy
`HL-REQ-TRUST-RECEIPTS`. An existing issuer needs an authorized migration with
history preservation, a fenced writer and a verified recovery point.

| Input | Selection |
| --- | --- |
| Private bundle policy | Set `openxpki_bundle_audit_required: true` before building. Use upstream configuration [0aa2db0](https://github.com/openxpki/openxpki-config/tree/0aa2db093e6f0573dd296c69c98c0e61d03bdf48) with both supplied MariaDB schemas and the Local backend. The bundle carries a `receipt-required` marker. |
| Private issuer configuration | Supply `openxpki_audit.profile` with the [shared client fields](../engineering/audit-receipts.md#select-the-broker-and-state-evidence). Use a distinct protected store, the independent receiver scope and the reviewed `ca-1` producer identity. Pin the matched 3.34.0 backend package. The realm comes from `openxpki_realm`. |
| Receiver policy | Authorize exactly `issuer.issue` with decision `issued` and `issuer.revoke` with decision `revoked` for the issuer's authenticated certificate. Check all replicas. Keep client keys and reviewer custody separate. |
| Client material | After inactive installation, provision `authority-ca.pem`, `qualification.pem`, `client.pem` and `client.key` privately in `/etc/homelab-issuer/audit/` owned by `issuer-receipt`. Use regular single-link files with mode 0400 or 0600. Keep the independent reviewer's signing key off this host. |

During inactive installation, MariaDB accepts no certificate imports. On first
authorized activation the helper binds the installed public root and issuer in the
empty registry. It derives native lookup identifiers using the pinned
[OpenXPKI parser convention](https://github.com/openxpki/openxpki/blob/5c0389789c6275095aec7d6db2dbd85cd5869405/core/server/OpenXPKI/Role/CertAndReqParser.pm#L365-L381).
The import guard checks separate SHA-256 pins over each public certificate in
OpenXPKI's normalized PEM form. It reserves both identifiers even for leaf requests.
Verify the approved chain, SHA-256 fingerprints and signing identity independently.
The existing generation must match on reactivation and after restore.

The [native approval workflows](../../tier-0/ansible/roles/openxpki_bundle/tasks/receipts.yml)
keep separate requester and approver roles. Submit renewals as new approved requests.
The audited profile closes auxiliary enrollment, bulk and entity revocation. A
custodian must use the same guarded workflows. Only permanent revocation is
selected. Hold, reinstatement, alternate writers and additional CA generations
need separate design and verification before admission.

The [issuer database extension](../../tier-0/ansible/roles/openxpki/files/issuer_receipt.sql)
uses [transactional triggers](https://mariadb.com/docs/server/server-usage/triggers-events/triggers/trigger-overview)
on the [pinned backend schema](https://github.com/openxpki/openxpki-config/blob/0aa2db093e6f0573dd296c69c98c0e61d03bdf48/contrib/sql/mariadb-backend-schema.sql).
Keep the native application, session account, socket worker, independent reviewer
and database administrator separate. The application cannot select held bytes or
edit the outbox. The worker has narrowly scoped write access to confirm the
original and release its exact bytes. Review every other principal with database,
signer, administrative API, backup or workflow access before qualifying the site.

Provide a read-only independent observer for the original workflow and
`homelab_outbox`. The [worker](../../tier-0/ansible/roles/openxpki/files/issuer_receipt.py)
derives the canonical event from the frozen owner record, workflow and final
status. Use its private `describe` response for correlation. Require a current
[independent witness](../engineering/audit-receipts.md#select-the-broker-and-state-evidence)
before live release. Keep the selected witness wait and network response within
the 24-second worker budget and the 30-second workflow exchange. A missing proof,
late response or changed original keeps the gate pending. Leaf release also requires
the original workflow to be running in `CHECK_RECEIPT` before its reap deadline.
The worker locks and rechecks that workflow after the remote exchange.

Before admitting service, exercise [issuer receipt recovery](../operations/03-cryptography/certificate-authority.md#how-do-i-resolve-a-pending-issuer-receipt)
and [compare all routes](../engineering/audit-receipts.md#compare-coverage-with-the-selected-model).
Verify the portal, CLI, direct API, publication directory and every enabled
integration against the same held leaf. Record actual storage durability,
restoration and independent reviewer evidence separately.

## Reconciliation and activation

The deployment binding pins configuration checksum, package versions and secret
digest. Routine reruns reconcile that same set; changes require a rehearsed upgrade
or credential-rotation procedure. Do not delete a binding or initialization receipt
to bypass it. Failed schema imports or missing tables require explicit recovery.

Installation leaves signing daemons disabled until activation. Activation checks
required local state and the expected unexpired CA certificate, then enables the
native services and checks the local API. Token creation/import, provider-specific
permissions, actual signing, CRL freshness, forwarding, backup and restore acceptance
are separate controlled operations. No ACME bridge, OCSP responder or application HA
is implied by this runtime installer.

## References

[1]: https://github.com/openxpki/openxpki-config/tree/community

1. [OpenXPKI production configuration and native schemas][1]
2. [Native MariaDB database module: initialization imports are not inherently idempotent](https://docs.ansible.com/projects/ansible/latest/collections/ansible/mariadb/mariadb_db_module.html)
3. [Native persistent filesystem and bind mounts](https://docs.ansible.com/projects/ansible/latest/collections/ansible/posix/mount_module.html)
