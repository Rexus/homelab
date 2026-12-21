# Keycloak federation contract

<a id="keycloak-with-external-freeipa"></a>
<a id="table-of-contents"></a>
<a id="step-1-configure-the-identity-provider"></a>
<a id="1-create-local-inputs-and-select-the-cluster"></a>
<a id="3-select-the-secret-owner"></a>
<a id="4-create-and-fill-the-encrypted-bootstrap-input"></a>
<a id="5-render-database-preparation"></a>
<a id="6-inspect-and-prepare-the-database"></a>
<a id="7-commission-the-nas-backup-destination"></a>
<a id="8-render-the-completed-selection"></a>
<a id="9-install-the-reviewed-application-and-federation"></a>

Follow [Stage 5, actions 12-23](../README.md#step-12-select-the-existing-cluster-and-identity-provider-inputs)
for the continuous first installation. This page owns the native federation/certificate contract;
it is not a second application or database installer. FreeIPA stays on its original dedicated hosts.

**Working repository:** `<prefix>-tier-0/`.

<a id="configure-and-install"></a>
<a id="step-2-supply-private-certificates-and-credentials"></a>
<a id="step-3-prepare-the-database-and-backup"></a>
<a id="step-3a-scheduled-nas-backups-main-path"></a>
<a id="step-3b-objectwal-backups-alternative"></a>
<a id="step-4-install-keycloak-and-federation"></a>
<a id="2-edit-the-identity-provider-settings"></a>

## First-install locations

| Work | Stage action |
| --- | --- |
| Target, service inputs and backup choice | [12-13](../README.md#step-12-select-the-existing-cluster-and-identity-provider-inputs) |
| Accepted Secret owner, externally issued TLS and bind-only directory reader | [14](../README.md#step-14-supply-private-certificates-and-credentials) |
| NAS-only database preparation and destination commissioning | [15-17a](../README.md#step-15-render-database-preparation) |
| Object/WAL alternative | [17b](../README.md#step-17-commission-the-selected-backup-destination) |
| Completed render, reviewed apply and acceptance | [18-20](../README.md#step-18-render-the-completed-keycloak-selection) |

## Private material

| Required private material | Contract |
| --- | --- |
| `keycloak-bootstrap`, `keycloak-db` | Independent bootstrap administrator and database credentials |
| `freeipa-ca`, `keycloak-tls` | Trusted LDAP CA bundle; approved HTTPS leaf/key/chain for the selected IdP DNS name |
| `keycloak-db-ca`, `keycloak-db-server`, `keycloak-db-replication` | External DB trust, server leaf covering the read/write service name, and client-auth replication identity |
| `keycloak-db-file-backup` | Files mode: client-auth CN `keycloak-db-file-backup`, matching key and server trust |
| `keycloak-db-backup` | Object/WAL alternative only: independently scoped object credentials and endpoint trust |

Use the [exact namespace/key and certificate contract](../../stage-06-secrets/procedures/control-applications.md#secrets-and-certificates).
Obtain all leaves through qualified issuance before apply; the Stage 2 TLS-server
policy does not supply client-auth profiles. No CA private key or later Vault
dependency belongs in these inputs. Keep TLS verification enabled on the controller.

## Federation and authorization

Native `community.general` modules configure the realm and LDAP provider. The
provider is read-only, uses `uid` and FreeIPA `ipaUniqueID`, and maps `groupOfNames`
membership through `member` DNs. Unspecified built-in attribute mappers are
preserved. Self-registration and directory writes are disabled. [3]

Set `control_applications_ldap_url` to the replicated members' space-separated LDAPS URLs in failover order.
The starter tries `idm-1`, then `idm-2`, using each member's TLS identity and a bounded connection timeout. [4]
Verify read access, disabled-account behavior, group hierarchy and membership
removal against the real directory before accepting federation.

Later services use the same realm. Set `control_applications_register_clients`
when installing those consumers to register exact callbacks and a `groups` claim
through the native Keycloak API. Supply each confidential-client secret privately
and use the identical value in its consumer. NetBox grants no initial permissions;
Vault roles require explicit groups and policies; Headlamp uses Kubernetes RBAC.
Apply the [service SSO gate](service-sso.md) before routine access.
For Headlamp, follow the native [Kubernetes API integration](kubernetes-sso.md),
including preserved X509 authentication and cold-start issuer-outage acceptance.

## Accept and recover

### 10. Test identity, audit delivery and restoration

Check the selected realm's user and admin event settings and the effective
`jboss-logging` listener on the installed version. Keep admin representations
disabled. The [Keycloak provider configuration](https://www.keycloak.org/server/all-provider-config#jboss-logging)
lists distinct success and error levels. Verify that both reach the JSON console
without exposing tokens, credentials or sensitive details. Avoid enabling broad
debug logging to obtain a missing success event.

Match a successful and a refused sign-in, a credential change and session logout
to the original in the correct node's protected stream. Check placement for the
event time, including after a pod move. Retain the private realm and workload
evidence. The [controller withdrawal check](../../../operations/04-identity.md#where-is-the-protected-original-for-an-access-decision)
is a different source. An absent or unsafe event leaves that path open.

| Check | Evidence |
| --- | --- |
| Discovery | The HTTPS discovery document reports the exact selected issuer |
| Federation | Allowed user, denied user, disabled user and removed group membership behave as approved |
| Audit | Authentication and administrative changes arrive through protected cluster stdout collection |
| Backup | Completed verified file set, or base backup plus archived WAL for the selected object/PITR path; restore into a separate CNPG cluster and exercise a login |
| Failure | Test an application login with the first LDAP member unreachable, restore replication, restart an IdP replica, then test IdP outage |
| Recovery | Independent Kubernetes and Keycloak administration, database restore inputs and TLS material remain available |

The role checks database/endpoint health and initial backup completion. Human
login, event arrival, failover and clean-target restoration remain operator
acceptance checks. Restore the existing realm/database; reinstalling an empty
realm changes identity state and is not recovery.

Exercise the complete application login during directory loss. Upstream tracks authentication errors
when LDAP failover delays the login flow, which makes a real login part of release qualification. [5]

Continue with [ordinary user enrollment](../README.md#20a-enroll-the-ordinary-user-and-both-keys).
Keep recovery independent while preparing the workstation and the browser policy.
Then continue to [Kubernetes human SSO](../README.md#step-21-roll-out-kubernetes-api-human-sso).

## References

Official/maintainer guidance checked 2026-10-26; pins live in the example inputs.

1. [Maintained Keycloak chart](https://github.com/codecentric/helm-charts/tree/master/charts/keycloakx).
2. [Keycloak production containers](https://www.keycloak.org/server/containers).
3. [Native Ansible LDAP federation module](https://docs.ansible.com/projects/ansible/latest/collections/community/general/keycloak_user_federation_module.html).
4. [Keycloak LDAP connection failover](https://www.keycloak.org/docs/latest/server_admin/#connecting-to-multiple-ldap-servers-for-failover).
5. [Keycloak delayed-failover authentication report](https://github.com/keycloak/keycloak/issues/49595).
