# Certificate authority design

The infrastructure certificate authority (CA) turns approved names and public keys
into certificates, with issuance history, renewal and revocation. An offline root
authorizes online issuers; routine issuance then runs independently of identity,
Kubernetes and the secret service.

## Trust hierarchy

The [cryptography overview](README.md#completed-design) owns the cross-tier trust
map, including optional application and lab authorities. This view expands the
two Tier 0 issuers under the infrastructure root.

<a id="offline-ceremony-design-view"></a>

[![OpenXPKI and FreeIPA subordinate requests, manual ORCA custody, and public-object publication](../../../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)](../../../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)

*Figure: The protected controller and ceremony custodian transfer each approved public CSR
to ORCA and return the matching signed chain. The labelled paths are manual material handoffs near the
offline boundary. The root and each issuer retain their own private key and history.*
The [native ceremony model](../../../../architecture/models/trust/HomelabOfflineCertificateAuthority.sysml)
binds the reference authorities and the approval, signing and recipient checks. See the
[signing exchange sequence](#figure-root-signing-exchange) for order, separate issuer publication and
independent relying-party trust verification.
In SkyView, open [HomelabOfflineCertificateAuthority.sysml](../../../../architecture/models/trust/HomelabOfflineCertificateAuthority.sysml)
and select **Trust | Offline CA ceremony**.

<details>
<summary>Issuer trust hierarchy and the consumers each authority signs for</summary>

<a id="reference-trust-hierarchy"></a>

| Scope | Named elements |
| --- | --- |
| Tier 0 | Identity issuing CA · Directory authority<br>Infrastructure issuing CA · Independent runtime<br>Host / identity certificates<br>Infrastructure certificates |
| Ungrouped | Offline root CA · Independent custody |

| From | Relationship | To |
| --- | --- | --- |
| Identity issuing CA · Directory authority | Issue → | Host / identity certificates |
| Infrastructure issuing CA · Independent runtime | Issue → | Infrastructure certificates |
| Offline root CA · Independent custody | Authorized subordinate signing ⇢ | Identity issuing CA · Directory authority<br>Infrastructure issuing CA · Independent runtime |
*Figure: Authorized subordinate signing; no network route. The offline root authorizes two sibling
issuers. Upward arrows represent certificate signing, so neither routine issuance nor shared root
trust grants access to the other issuer.*

</details>

These arrows represent certificate signing, not network connections. The directory
pair replicates one identity CA; it does not create an unrelated issuer per host.
External signing uses FreeIPA's two-phase CA installation interface. [1]
The infrastructure portal manages infrastructure-issuer records; sharing a root
does not combine FreeIPA's certificate inventory or administration with that portal.

## Contents

- [Trust hierarchy](#trust-hierarchy)
- [Service boundaries](#service-boundaries)
- [Enrollment and publication](#enrollment-and-publication)
- [Revocation and publication availability](#revocation-and-publication-availability)
- [Custody and recovery](#custody-and-recovery)
- [Alternatives and realization](#alternatives-and-realization)
- [References](#references)

## Service boundaries

The infrastructure issuer applies policy, the signing provider holds its key, and
the portal exposes authorized certificate workflows. Enrollment adapters translate
client protocols into a restricted issuer interface. Publication exposes signed
public objects to verifiers without exposing the key or administrative workflows.

| Function | Intended placement | Boundary |
| --- | --- | --- |
| Offline trust | Separately controlled ceremony system | Root key, CA database, subordinate signing and root CRLs; no routine online service [2] |
| Infrastructure issuance | Independent Tier 0 / Control runtime | Approved profiles, requests, approvals and certificate lifecycle |
| Application state | Issuer-owned database and protected configuration | Issuance/workflow history and sessions are recoverable with the signing identity |
| Identity issuance | Dedicated Tier 0 directory runtime | Its own supported CA custody and replication, separate from the infrastructure issuer |
| Enrollment adapter | Separate service at the issuer, when selected | ACME-to-authenticated-RPC translation; no CA policy or root authority |
| Public trust objects | Stable Tier 0 publication endpoint, optionally independently mirrored | Signed CA certificates and fresh CRLs only; no signing key or portal administration |

The infrastructure issuer starts and recovers using local database/configuration, bootstrap resolution,
independent administration and its selected key provider. It does not require FreeIPA,
Keycloak, Vault, cluster ingress or Tier 1/2 services. Optional federated portal login
retains independently tested recovery access.

## Enrollment and publication

### What leaves the offline root?

The root signs an approved issuer's **public key**. A certificate signing request (CSR) carries
that public key and the requested identity. The issuer keeps its own private key;
the root does not create or distribute that key. Public CA certificates establish trust only
after a relying party accepts the root through its trusted distribution process.

`root.pem` / `root.cer` contain the root's **public** key and certificate. `issuer.pem` certifies
the issuer's different public key. `root.crl` is the root's signed revocation list. None contains
a private signing key; encrypted backup archives follow a separate recovery path.

<a id="figure-root-signing-exchange"></a>

<a id="reference-what-leaves-the-offline-root"></a>

1. **Online issuer → Online issuer** — Keep private key locally, create public CSR
1. **Online issuer ⇢ Custodian** — Public CSR and recorded key hash
1. **Custodian → Offline root** — Transfer and approve public CSR
1. **Offline root → Offline root** — Unlock original state, authorize signing
1. **Note for Offline root** — Private root key stays offline
1. **Offline root ⇢ Custodian** — Issuer certificate, root certificate / CRL
1. **Custodian → Online issuer** — Install signed issuer certificate and root trust
1. **Custodian → Public-object endpoint** — Transfer public root certificate / CRL
1. **Online issuer → Public-object endpoint** — Publish issuer certificate / signed issuer CRL
1. **Custodian → Relying client** — Distribute accepted root trust and fingerprint
1. **Relying client → Public-object endpoint** — Fetch public certificates / CRLs
1. **Public-object endpoint ⇢ Relying client** — Public certificates / signed CRLs
1. **Relying client → Relying client** — Verify trust and signatures

Offline authorization followed by public trust distribution. The custodian transfers
public requests/results; the arrows do not introduce a network route to the root. Both private
signing keys stay with their owners. An independently encrypted root backup is separate recovery
custody, not public key distribution.

The reference maps these roles to ORCA, the protected controller and `ca-1`'s publication endpoint.
Issuer and publication are separate responsibilities even when they share that initial host.
The [second root visit](../../../03-deployment/stage-02-trust/procedures/offline-root.md#sign-a-subordinate)
supplies the signed issuer certificate; the deployment then publishes `root.cer` and `root.crl`.

### Routine online issuance

<a id="reference-routine-online-issuance"></a>

| Scope | Named elements |
| --- | --- |
| Tier 0 | Operator portal<br>Optional adapter · Qualified integration<br>Issuance policy · and lifecycle<br>Signing provider · Selected custody<br>Issuer records<br>Trust-object endpoint · Certificates / CRLs |

| From | Relationship | To |
| --- | --- | --- |
| Operator portal | Authorized workflow → | Issuance policy · and lifecycle |
| Optional adapter · Qualified integration | Authenticated RPC → | Issuance policy · and lifecycle |
| Issuance policy · and lifecycle | Permitted signing → | Signing provider · Selected custody |
| Issuance policy · and lifecycle | Persist → | Issuer records |
| Issuance policy · and lifecycle | Publish signed objects → | Trust-object endpoint · Certificates / CRLs |
*Figure: Portal and adapter requests enter issuer policy from the left. The issuer uses its selected
key provider, retains records and publishes signed trust objects through separate output contracts.*

The placement view separates access from authority. The sequence below follows one
authorized leaf request; an operator portal and an automated adapter both reach
issuer policy through their selected interface. The adapter is optional, separately
qualified integration work, not an endpoint supplied by the baseline portal installer.

<a id="reference-routine-online-issuance-2"></a>

1. **Certificate consumer → Portal or enrollment adapter** — Authenticated request and public-key CSR
1. **Portal or enrollment adapter → Infrastructure issuer** — Request through authorized interface
1. **Infrastructure issuer → Infrastructure issuer** — Check identity, names, profile and required approval
1. **Infrastructure issuer → Signing provider** — Sign using approved issuer key
1. **Signing provider ⇢ Infrastructure issuer** — Signature or explicit error
1. **Infrastructure issuer → Infrastructure issuer** — Retain issuance and workflow records
1. **Infrastructure issuer ⇢ Portal or enrollment adapter** — Issued certificate and chain, or failure
1. **Portal or enrollment adapter ⇢ Certificate consumer** — Enrollment result
*Figure: The consumer receives a certificate only after issuer authorization and successful signing;
the root key is absent from this routine workflow.*

Each tier's enrollment clients contact the infrastructure issuer directly. Renewal
follows the selected enrollment contract; it does not grant broader names or profiles.
Verifiers retrieve published CA certificates and fresh certificate revocation lists
(CRLs) independently of this issuance exchange.

Community enrollment includes SCEP, EST and RPC; native ACME is Enterprise-only. [3]
The acme2certifier OpenXPKI handler supplies a possible Community ACME adapter, not
an automatic guarantee of compatible authorization, renewal or recovery. [4]
Portal approval and automated enrollment are separate workflows. Backend policy binds
the authenticated identity to allowed names, SANs, leaf profiles, usages and validity;
submitted profile names or ACME External Account Binding alone do not grant issuance.
OpenXPKI's enrollment policy supports signer authorization and profile mapping. [5]

CA administration and subordinate-CA signing are never normal enrollment permissions.
The design requires publication to remain reachable during the required outage envelope without portal login;
clients verify signed objects. Publishing revocation data and enforcing it at a client
are separate responsibilities. No OCSP responder is implied by the Community CA;
that is a separately selected component when required. [6]

## Revocation and publication availability

A **CRL is a signed file**, not another CA or server. The signer and the HTTP server serving that
file have different responsibilities. Certificates identify their distribution URL. [8]

| List | Signed by | Covers | Reference publication |
| --- | --- | --- | --- |
| `root.crl` | Offline root | Subordinate CA certificates, including the infrastructure issuer | Controlled transfer to the public-object endpoint |
| `issuer.crl` | Infrastructure issuer | Service certificates issued by that authority | Native online CRL workflow |

**Small installation:** the selected realization runs both issuance and read-only publication on
`ca-1`. A stable `pki` name initially points there; the administrative portal uses `ca`. This is one
publication host, not a highly available service. The independent deadline checker detects stale or
unreachable root publication; it does not renew the root CRL.

**Availability growth:** independently hosted, read-only publication replicas are a suitable next
step when readers must survive issuer/host maintenance. Preserve the exact embedded URLs behind a
qualified health-checked endpoint. Replicate only verified signed public objects; check signature,
issuer, freshness and rollback, and monitor each replica and the consumer-facing route. HTTP can
serve these signed objects without requiring the same PKI to validate its own download channel. [8]

This is publication redundancy, not replicated CA state or signing authority. It cannot issue a new
CRL when its signer is unavailable, and an expired copied CRL is still expired. The current installer
does **not** provision this replica/endpoint path. An existing qualified publication service can
satisfy that contract; DNS round-robin alone does not establish failover.

Choose the stable publication name before signing production certificates. For existing certificates,
retain their original URL and path, moving its serving target when required rather than silently
changing issuance policy. See [installation inputs](../../../03-deployment/stage-02-trust/README.md#step-3-select-the-image-host-and-data-disk)
and [publication operations](../../../05-operations/03-cryptography/certificate-authority.md#where-are-root-and-issuer-crls-served).

## Custody and recovery

The root, infrastructure issuer, FreeIPA CA and Vault seal have separate key purposes.
Each can select its own [A-D custody variant](03-hsm-selection.md). A reachable USB gateway
or network HSM is not an OpenXPKI provider until the exact runtime, module, mechanisms,
key attributes and permissions have been qualified together.

One active issuer with rehearsed recovery is the initial availability model. More HSMs
can improve the selected key-provider service, but do not replicate the CA database,
sessions or workflows. An application-HA variant must cover all those state boundaries.

The recovery set includes database, approved configuration, signing-provider recovery,
administrative access and OpenXPKI DataVault material. DataVault protects application
data and is unrelated to HashiCorp Vault; losing its material can prevent recovery. [7]
Routine reconciliation must fail on a missing signing identity, never generate a new
CA or overwrite issuance/revocation state. Image rollback is not database rollback.

## Alternatives and realization

The offline root is called **ORCA (Offline Root CA)** in the deployment guides. Its reusable kit
prepares tools and policy separately from online automation; the retained root is opened only for
authorized signing and CRL ceremonies. The [first visit and later signing](../../../03-deployment/stage-02-trust/procedures/offline-root.md)
and [routine recovery/maintenance](../../../05-operations/03-cryptography/offline-root.md) implement that boundary.

Separate the replaceable operating environment from the persistent signing identity. An approved
public live image can carry the tools; independent encrypted storage retains the root key, database
and CRL counters. Build updates without root custody attached, then reopen the same state offline.
The [ceremony environment](../../../03-deployment/stage-02-trust/procedures/ceremony-environment.md)
also separates hardware administration from ordinary deployment. A VM additionally trusts its
hypervisor; removing its NIC does not isolate it from host administrators.

The live image is a shared tool kit, not a shared signing identity. See
[the live-session lifecycle and separate unlock credentials](../../../03-deployment/stage-02-trust/procedures/ceremony-environment.md#understand-the-live-image)
before selecting custody. In the current ORCA wrapper the root key is an encrypted software key;
selecting an HSM for `ca-1` does not move the root key into that device.
The optional [FIDO2 disk-unlock path](../../../03-deployment/stage-02-trust/procedures/orca-disk-unlock.md)
adds token/PIN/touch to routine volume access while retaining independent passphrase recovery;
it does not change root-key authorization or signing-provider custody.

The reference uses OpenXPKI Community as the permanent infrastructure issuer and
portal, with local MariaDB state and clca for offline root ceremonies. FreeIPA retains its own identity CA
as the root's sibling issuer. HashiCorp Vault remains a secret service. These choices
realize the distinct roles in the trust hierarchy rather than replacing one another.

An existing independently operated CA, another qualified issuer or Enterprise native
ACME can satisfy the same outward contract. Selecting one changes the integration,
not tier ownership or root custody. The reference OS/package exception and Community
boundaries belong to the [issuer deployment contract](../../../03-deployment/stage-02-trust/procedures/issuer.md).
The [support map](../../implementation-support.md) records installer coverage;
[CA operations](../../../05-operations/03-cryptography/certificate-authority.md) owns maintenance evidence.

Follow [Cryptographic trust](../../../03-deployment/stage-02-trust/README.md) for installation
and [cryptographic trust operations](../../../05-operations/03-cryptography/README.md) for ongoing tasks.

## References

Sources 1-7 checked 2026-10-17; CRL publication reference checked 2026-11-17.

1. [FreeIPA Ansible server role: externally signed CA](https://github.com/freeipa/ansible-freeipa/blob/master/roles/ipaserver/README.md)
2. [clca: offline CA state and supported key interfaces](https://github.com/openxpki/clca/blob/master/README.md)
3. [OpenXPKI endpoint and edition boundaries](https://openxpki.readthedocs.io/en/master/frontend/endpoints.html)
4. [acme2certifier OpenXPKI handler](https://github.com/grindsa/acme2certifier/blob/master/docs/openxpki.md)
5. [OpenXPKI enrollment authorization and profiles](https://openxpki.readthedocs.io/en/master/lifecycle/enrollment.html)
6. [OpenXPKI maintainer clarification: separate OCSP responder](https://sourceforge.net/p/openxpki/mailman/openxpki-users/thread/1193537499.1054529.1632739794972%40mail.yahoo.com/)
7. [OpenXPKI configuration and DataVault recovery material](https://github.com/openxpki/openxpki-config/blob/community/QUICKSTART.md)
8. [RFC 5280: CRL distribution points and signed revocation lists](https://www.rfc-editor.org/rfc/rfc5280.html#section-4.2.1.13)
