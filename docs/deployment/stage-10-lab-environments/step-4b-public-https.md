# Step 4b: Publish a website with verified HTTPS

**Branch from:** [Step 4](README.md#step-4-select-website-exposure), option **4b**, after the private
website and origin TLS are accepted. Private-only applications skip this option.
**Change:** publish the accepted website through the selected edge pool with verified HTTPS.
**Return:** [Step 5](README.md#step-5-connect-the-selected-signals) after public access, renewal
and denied-path checks; finish collection and recovery.

Use Let's Encrypt for browser-facing trust and the private PKI for verified
proxy-to-origin TLS. The public edge holds no CA signing or root key.
This optional path uses the existing Tier 2 HAProxy/keepalived pool.

<a id="figure-public-https"></a>

## Expected outcome: verified public certificates

[![Optional Public Certificate Distribution](../../../architecture/generated/service-access/PublicCertificateDistribution.svg)](../../../architecture/generated/service-access/PublicCertificateDistribution.svg)

**Design view:** The Tier 2 controller uses the public ACME authority and the selected edge pool.
The deployment figure below includes the public and backend TLS trust paths. [SysML source](../../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml).
In SkyView, open [HomelabAccessProductArchitecture.sysml](../../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml)
and select **Optional Public Certificate Distribution**.


<a id="reference-expected-outcome-verified-public-certificates"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":18,"rankSpacing":18,"padding":10,"subGraphTitleMargin":{"top":6,"bottom":16}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  Authority["Existing public<br/>ACME authority"]
  subgraph T2["Tier 2"]
    direction LR
    Controller["Ansible controller<br/>Private order state<br/>Renewal timer"]
    subgraph Network["Edge Network / external_edge"]
      direction TB
      VIP{{"Configured VIP<br/>HTTP-01 listener"}}
      Pool["Edge Services<br/>lb-1 / lb-2 / lb-3<br/>HAProxy / local HTTP-01"]
      VIP ~~~ Pool
    end
    Controller ~~~ Network
  end
  Authority ~~~ T2
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  classDef tier2 fill:#f2f2f2,stroke:#a6a6a6,color:#404040
  classDef traffic fill:#d8cbb9,stroke:#83715a,color:#352a1e
  classDef actor fill:#edf0f3,stroke:#697682,color:#293642
  class Controller,Authority actor
  class Pool services
  class VIP traffic
  class Network network
  class T2 tier2
```

**IaC:** *Figure: The controller orders certificates and deploys verified PEM files to the existing edge pool. The
public authority validates HTTP-01 through the configured VIP; origin trust remains private PKI.*
Tier 2 [public HTTPS inputs](../../../tier-2/ansible/group_vars/public-https.yml.example),
[certificate recipe](../../../tier-2/ansible/playbooks/maintenance/public-certificates.yml) and
[controller timer recipe](../../../tier-2/ansible/playbooks/deployment/public-certificate-schedule.yml).
These configure existing edge hosts/controller, not new VMs, DNS, origins or a public CA.
The [edge deployment view](../stage-07-delivery/procedures/edge-proxy.md#figure-edge-pool) owns the guest resources.

<a id="figure-public-https-issuance"></a>

### Certificate order and deployment


<a id="reference-certificate-order-and-deployment"></a>

```mermaid
%%{init: {"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif","sequence":{"actorFontSize":14,"messageFontSize":14,"noteFontSize":14}}}%%
sequenceDiagram
  participant Controller as Ansible controller
  participant CA as Public ACME authority
  participant Edge as Edge pool / VIP
  Controller->>CA: Account / certificate order
  Controller->>Edge: Deploy HTTP-01 challenges to members
  CA->>Edge: HTTP-01 validation through VIP
  CA-->>Controller: Issued certificate
  Controller->>Edge: Deploy verified PEM files to members
```

**Workflow:** *Figure: The controller deploys the challenge before the authority validates it through the VIP.
The same controller then installs the issued certificate on each selected member. The placement
view above omits these arrows so that order and network placement remain readable.*
The [public-certificate recipe](../../../tier-2/ansible/playbooks/maintenance/public-certificates.yml)
owns challenge deployment, validation and certificate installation.

**Working repository:** `<prefix>-tier-2` (source: `tier-2/`).
**Prerequisites:** prepared Enterprise Linux edge hosts/VIP, Linux Ansible controller
with OpenSSL and system CA trust, community.crypto, valid origin certificates,
accepted audit forwarding and authorized public DNS/firewall access.
If the edge pool does not exist, follow the
[edge provisioning path](../stage-07-delivery/procedures/edge-proxy.md#configuration),
then return here before publishing a website.

## Contents

1. [Create the inputs](#step-1-create-the-https-inputs)
2. [Configure DNS and trust](#step-2-configure-dns-backend-trust-and-reachability)
3. [Reconcile HTTP bootstrap](#step-3-reconcile-the-http-bootstrap-edge)
4. [Rehearse issuance](#step-4-rehearse-certificate-issuance)
5. [Issue production](#step-5-issue-the-production-certificate)
6. [Configure renewal](#step-6-configure-unattended-renewal)
7. [Install/test the timer](#step-7-install-and-test-the-renewal-timer)
8. [Accept and operate](#step-8-accept-and-operate)
- [References](#references)

<a id="prepare-inputs-and-reachability"></a>

## Step 1: Create the HTTPS inputs

Use the [certificate-deployment figure](#figure-public-https) to check the controller, edge and validation path.

From the **Tier 2 root**, create the private override:

Run from **`<prefix>-tier-2/`**.

```bash
cp -n ansible/group_vars/public-https.yml.example ansible/group_vars/public-https.yml
```

## Step 2: Configure DNS, backend trust and reachability

Edit in **`<prefix>-tier-2/`**.

- `ansible/group_vars/public-https.yml`: Approved DNS names, edge mapping, ACME account and
  staging/production gates.

Start with Tier 2's [public HTTPS example](../../../tier-2/ansible/group_vars/public-https.yml.example).
Edit `ansible/group_vars/public-https.yml`, preserving existing host addresses,
VIP/interface and keepalived settings. These inputs own ports 80/443 and replace
the generic raw frontend list. Use a dedicated edge: the role owns nginx's main
configuration for loopback-only HTTP-01 serving.

| Input | Selection |
| --- | --- |
| `edge_acme_domains` | Exact public DNS names, no wildcard; all must resolve/reach this edge |
| `edge_acme_email`, `edge_acme_terms_agreed` | Monitored contact and explicit subscriber agreement |
| `edge_acme_state_directory` | Private persistent Tier 2 controller directory outside Git |
| `edge_acme_production` | False for rehearsal; true only after staging succeeds |
| `edge_backend_trust_files` | Independently verified private CA chain; controller source and safe destination name |
| Backend server `tls`, `verify_hostname`, `ca_file` | TLS required; exact expected DNS SAN and trusted origin chain |
| `edge_public_request_rate` | Per-source requests per ten seconds; default 100, tune for shared NAT |
| `edge_acme_remaining_days` | Renewal threshold; default five days; review against actual certificate lifetime |

1. Point every public A/AAAA record at a reachable edge address. Remove an AAAA
   record if IPv6 is not actually served. Allow inbound TCP 80/443 to the VIP,
   outbound HTTPS to ACME and edge-to-approved-origin TLS only. Do not expose the
   loopback challenge listener, HAProxy admin socket, CA portal or origin directly.
2. If CAA is used, authorize `letsencrypt.org`; restrict account/challenge
   parameters only after testing the actual configuration. Protect registrar/DNS
   administration with MFA and scoped credentials. HTTP-01 requires port 80 and
   does not issue wildcard certificates. [1][2]
3. Verify the origin chain/SAN independently. This path requires both CA validation
   and hostname verification; encryption with `verify none` is not acceptable.

<a id="rehearse-then-enable-production"></a>

## Step 3: Reconcile the HTTP bootstrap edge


From the Tier 2 repository, reconcile the HTTP bootstrap edge:

Run from **`<prefix>-tier-2/`**.

```bash
bash scripts/deploy.sh edge --ansible-only --playbook deployment/edge-proxy.yml \
  --ansible-vars ansible/group_vars/public-https.yml
```

## Step 4: Rehearse certificate issuance

Before a production certificate exists, only HTTP-01 is served; other HTTP
requests return 503 and there is no public TLS listener. With
`edge_acme_production: false` and the subscriber terms accepted:

Run from **`<prefix>-tier-2/`**.

```bash
bash scripts/deploy.sh edge --recipe maintenance --playbook maintenance/public-certificates.yml \
  --ansible-vars ansible/group_vars/public-https.yml
```

Staging/account state is separate from production; staging certificates are never
installed on the public listener. Confirm authorization on every named domain,
then continue below.

## Step 5: Issue the production certificate

In **`<prefix>-tier-2/ansible/group_vars/public-https.yml`**, set `edge_acme_production: true`
only after the staging authorization succeeds. Run from **`<prefix>-tier-2/`**:

```bash
bash scripts/deploy.sh edge --recipe maintenance --playbook maintenance/public-certificates.yml \
  --ansible-vars ansible/group_vars/public-https.yml
```

Require the verified production chain, hostname and intended origin before relying on the website.

The native module creates account/leaf keys and fulfills HTTP-01 on every edge
node before finalization. The role checks chain, SAN set, key match and validity,
then installs a private PEM and validates HAProxy before reloading.
It does not opt into a short-lived ACME profile. Do not assume a fixed 90-day
Let's Encrypt lifetime; profile lifetimes and compatibility evolve. [3]

<a id="schedule-renewal"></a>

## Step 6: Configure unattended renewal

Keep unattended Tier 2 SSH/become access narrowly scoped to this edge.
Back up the private controller account/key/state and inputs encrypted and off-host.
Run only one order process per state directory; serialize manual runs against the
same `renew.lock` used by the scheduler. A failed order may require a new
authorization on retry; preserve diagnostics without printing private keys.

The controller-local
[schedule recipe](../../../tier-2/ansible/playbooks/deployment/public-certificate-schedule.yml)
installs a systemd timer, not a daemon on each edge. Supply a private vars file:

Do this **after** Step 5 has issued and accepted the production certificate. On **the authorized
Tier 2 controller**, make the production inputs, state, SSH/become access, Ansible and collections
usable by the scheduled non-root user without an interactive shell or password prompt.
An activated terminal virtual environment is not inherited by a systemd service.

| Scheduler input | Value |
| --- | --- |
| `public_certificate_schedule_enabled` | true, explicit opt-in |
| `public_certificate_schedule_user` | Existing non-root automation user |
| `public_certificate_schedule_repository` | Absolute Tier 2 repository root |
| `public_certificate_schedule_inputs` | Absolute private production override, mode 0600, owned by that user |
| `public_certificate_schedule_state` | Same private state directory, mode 0700, owned by that user |

## Step 7: Install and test the renewal timer

Run from **`<prefix>-tier-2/`** on that controller, using its authorized sudo configuration.
Add `--ask-become-pass` only if that account requires an interactive sudo password.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg \
  ansible-playbook -i localhost, ansible/playbooks/deployment/public-certificate-schedule.yml \
  -e @/absolute/private/renewal-schedule.yml
```

On **that same controller**, test the actual scheduled service, not another interactive renewal:

```bash
sudo systemctl start public-certificate-renewal.service
sudo systemctl show public-certificate-renewal.service -p Result -p ExecMainStatus
sudo systemctl status public-certificate-renewal.timer --no-pager
```

Require `Result=success`, `ExecMainStatus=0` and an active timer. Investigate service/journal failures
before relying on renewal; a successful interactive order alone does not qualify the timer's environment.

The timer runs twice daily with jitter and a native lock. Alert on failed jobs,
missed successful runs and externally observed expiry. A timer is not an alert
delivery system; test notifications while the controller is unavailable.

<a id="accept-and-operate"></a>

## Step 8: Accept and operate

Use the [public route case](../../../architecture/model/security-and-privacy/service-access/ServiceRouteVerificationCases.sysml)
for each approved hostname. From the intended client network, compare all A and AAAA
answers with the approved set. Trace each address through any translation to the
current VIP owner. Match the accepted hostname and selected backend to the same
revision. Verify each eligible owner's separate connection to the approved origin,
including the permitted destination and TLS identity. Keep the application result
and direct-origin denial with these findings. A successful challenge proves neither.

| Test | Required result |
| --- | --- |
| Public browser/OpenSSL check | Trusted public chain, exact hostname, supported TLS; no insecure verification flags |
| Wrong origin CA or SAN | Request fails closed; never fall back to cleartext or disabled verification |
| VIP move during HTTP-01 | Every eligible owner serves the challenge; validation/renewal completes |
| Unrecognized Host/SNI | Rejected; only intended website routes exist |
| Renewal/reload | New valid PEM on every edge; live connection test after reload |
| ACME/controller failure | Existing valid service remains; independent failure/expiry alerts arrive |
| Traffic spike | Measured rate-limit behavior; shared-NAT impact acceptable; upstream DDoS plan tested |
| Controller loss | Account/key state restored privately; renewal resumes without exposing CA credentials |

HSTS is enabled for the served hostname, without preload or includeSubDomains.
Keep port 80's challenge exception when redirecting. Complete the
[security controls](../../operations/03-cryptography/security-controls.md)
before treating this path as production-ready.

**Return:** [Stage 10, Step 5](README.md#step-5-connect-the-selected-signals) after HTTPS/renewal acceptance.

## References

Sources checked 2026-10-18.

1. [Let's Encrypt HTTP-01 requirements](https://letsencrypt.org/docs/challenge-types/)
2. [Let's Encrypt CAA configuration](https://letsencrypt.org/docs/caa/)
3. [Let's Encrypt certificate profiles](https://letsencrypt.org/docs/profiles/)
4. [Native Ansible ACME two-phase operation](https://docs.ansible.com/projects/ansible/latest/collections/community/crypto/acme_certificate_module.html)
