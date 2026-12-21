# Enable passwordless sign-in for one ordinary client

Run this optional procedure after [FreeIPA federation](keycloak.md) and
[service authorization](service-sso.md). The [Tier 0 role](../../../../tier-0/ansible/roles/keycloak_passwordless/tasks/main.yml)
prepares one loginless browser flow and binds one existing OpenID Connect client.
It preserves the default browser flow, directory, unrelated clients and recovery
administration. It never enrolls hardware or grants application privileges.

## 1. Review the shared policy and recovery path

If realm withdrawals require [independent receipts](../../../engineering/audit-receipts.md#prepare-the-withdrawal-writers),
plan a separate database owner, restricted application login and persistent
online sessions before provisioning. Verify the selected realm and federation
before the DBA installs the capture triggers. Keep new admission closed until
the [withdrawal and recovery checks](../../../operations/identity-withdrawal.md#withdraw-keycloak-access)
pass with an independent witness. Staging a passwordless flow alone leaves that decision open.

Work in the generated Tier 0 repository on an authorized controller. Preserve the
original realm, client settings and independently recoverable database. Test the
separate administrator route and recovery kit before changes. Serialize changes
to the client, authentication flows and shared policy for the whole review.

The [selected chart](https://raw.githubusercontent.com/codecentric/helm-charts/keycloakx-7.4.0/charts/keycloakx/Chart.yaml)
declares Keycloak 26.8.1. Confirm the installed version and [loginless setup](https://www.keycloak.org/docs/latest/server_admin/#_webauthn).
In **Authentication → Required actions**, enable WebAuthn Register Passwordless
without making it a default action. Keep public registration and password reset
disabled. In **Authentication → Policies → WebAuthn Passwordless Policy**, verify
the following realm-wide settings.

| Setting | Required selection |
| --- | --- |
| RP ID and extra origins | Exact Keycloak DNS hostname without port, no extra origins. Verify the browser's real HTTPS origin and issuer independently. |
| User verification and discoverable credential | Required for both. Use cross-platform authenticators and prevent duplicate authenticator enrollment. |
| Attestation | Direct, with the approved YubiKey model AAGUIDs only. Verify the approved attestation roots in the Keycloak truststore and demonstrate rejection of untrusted hardware. A model identifier alone cannot identify a device or prove PIN use. |
| Sessions | Disable Remember Me. Bound SSO idle, SSO maximum and access-token lifespan within the approved maximum. |

These settings affect other clients. Obtain the realm owner's approval and
requalify existing users, recovery and integrations before changing them manually.
Stop if the shared realm cannot support them. The role only reads these settings.

## 2. Stage the isolated flow

```bash
bash scripts/init-local-files.sh --setup identity-passwordless
```

Check `control_applications_hosts.keycloak`, `control_applications_keycloak_realm`
and the trusted `control_applications_https_ca_path` in
`ansible/group_vars/control_applications.yml`. Use a short-lived independent
administrative bearer token injected as `KEYCLOAK_ADMIN_TOKEN` through the protected
controller environment. Keep it out of files, command history and logs.

In `ansible/group_vars/identity_passwordless.yml`, pin the ordinary client ID and
internal UUID, exact redirects, lower-case AAGUIDs and maximum lifetime in
seconds. Select an enabled authorization-code client without a browser override.
The [Stage 5 CLI](../../../../tier-0/ansible/roles/control_applications/templates/sso-human-client.yml.j2)
uses public client `kubernetes-cli`, PKCE S256, no web origins and exactly
`http://localhost:8000` for its loopback callback. Other clients require HTTPS
redirects. Limit browser origins to the exact origins of those approved callbacks.
Every public client requires PKCE S256. Disable direct grants, implicit flow,
service accounts, device grants, JWT authorization grants, CIBA, token exchange
and full scopes. Review custom grant types separately. Remove offline access and token lifespan overrides.
Keep access to the application closed until acceptance.

Run the command below for each action. Start with `review`. Use the real review
action instead of Ansible check mode. On any failure stop and inspect the protected
records. A failed precondition grants no permission to bypass the check.

```bash
action=review
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, ansible/playbooks/deployment/identity-passwordless.yml \
  -e @ansible/group_vars/identity_passwordless.yml -e "keycloak_passwordless_action=$action"
```

After review, set `keycloak_passwordless_change_approved` and
`keycloak_passwordless_recovery_verified` true for the authorized change only.
Repeat with `action=prepare`. The dedicated flow must contain exactly one
**REQUIRED** WebAuthn Passwordless authenticator. No password, cookie or alternate
login execution is copied. The client remains unchanged. If preparation stopped
midway, inspect the unbound flow under owner control before retrying. The role
refuses to repair an unexpected flow in place.

## 3. Supervise enrollment and qualify the consumer

1. Check the person, the enabled FreeIPA account and the immutable directory ID
   against the workstation record. Use an independently authorized enrollment
   route. The new loginless client cannot enroll a person who has no credential.
2. In the Admin Console, find the exact federated user. Add **WebAuthn Register
   Passwordless** to that user's required actions. Have the user authenticate on
   the supervised route at the verified HTTPS origin. Select the external security
   key, enter the PIN locally and touch the primary key. Decline any offer to
   create a synced passkey. Label this registration so it can be withdrawn.
3. Remove the primary key. From the same user's **Account Console → Signing in**,
   add a second passwordless WebAuthn credential with the separate spare. Confirm
   two distinct records of type `webauthn-passwordless` and no pending user actions.
   If the selected account console lacks this option, use a supervised
   [registration action](https://www.keycloak.org/docs/latest/server_admin/#_webauthn)
   through the approved enrollment client. Keep administrator credentials under
   the separate administrative RP.
4. Test each key separately. Verify the spare has independent custody. Close
   enrollment sessions and withdraw temporary access. Check that ordinary sessions
   cannot add, replace or delete credentials outside the approved process. Withhold
   activation if any weaker enrollment or recovery route remains.

Record `keycloak_passwordless_federation_id` for the approved FreeIPA provider.
List each selected ordinary account in `keycloak_passwordless_users` with its
`uid`, Keycloak user `id`, and the two Keycloak credential record IDs as
`primary` and `spare`. Use actual public identifiers from the protected review.
The role checks both registrations, models, current account and federation link.

**The consumer enforces ordinary access.** The roster only selects accounts for
inspection. Any account with a qualifying credential elsewhere in this realm may
authenticate. The consumer
must independently restrict the exact issuer, audience and current ordinary
entitlement. Before activation prove refusal for an unlisted user, a disabled
account, an `_adm` identity enrolled elsewhere, unauthorized groups, stale sessions
and alternate sign-in paths. Review redirects and any identity-provider hints.
Set `keycloak_passwordless_ordinary_gate_verified` and
`keycloak_passwordless_enrollment_verified` true only for the verified selection.

## 4. Activate, verify or withdraw

Repeat with `action=activate`, then `action=verify`. The role compares the client
before binding and reads it back afterwards. A repeated activation should report
zero changes. Repeat the browser tests with a fresh session and an existing SSO
session. Check both keys, absence of password fallback, unknown-key refusal,
expiry, revocation and protected audit delivery. Repeat after any client or realm
change. A successful API comparison cannot establish browser or consumer behavior.

For withdrawal close access at the consumer, revoke retained sessions and tokens,
and obtain approval for `action=rollback`. This disables the selected client while
retaining its required browser binding and registrations. A later client enable
must still require WebAuthn. Verify denial and preserve evidence.

Suspend general client configuration for the quarantined client. Both the
[CLI template](../../../../tier-0/ansible/roles/control_applications/templates/sso-human-client.yml.j2)
and [confidential client setup](../../../../tier-0/ansible/roles/control_applications/tasks/clients.yml)
can re-enable it. Keep the consumer closed until the owner approves restoration,
the client passes `verify` again and fresh browser tests pass. Restoring any prior
login method requires separate approval. Clear the
approval flags and unset `KEYCLOAK_ADMIN_TOKEN` when finished.

The [Admin REST API](https://www.keycloak.org/docs-api/latest/rest-api/index.html)
supports creating a clean flow. The [collection module](https://docs.ansible.com/projects/ansible/latest/collections/community/general/keycloak_authentication_module.html)
starts from a copy, so this procedure uses the [native URI module](https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/uri_module.html).
