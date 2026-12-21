# Certificate authority design

The infrastructure certificate authority (CA) turns approved names and public keys
into certificates, with issuance history, renewal and revocation. An offline root
authorizes online issuers; routine issuance then runs independently of identity,
Kubernetes and the secret service.

## Trust hierarchy

The [cryptography overview](README.md#completed-design) owns the cross-tier trust
map, including optional application and lab authorities. This view expands the
two Tier 0 issuers under the infrastructure root.


<a id="reference-trust-hierarchy"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":20,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart BT
  subgraph T0["Tier 0"]
    direction BT
    Identity["Identity issuing CA<br/>Directory authority"]
    Infrastructure["Infrastructure issuing CA<br/>Independent runtime"]
    Hosts["Host / identity certificates"]
    Services["Infrastructure certificates"]
    Identity -->|Issue| Hosts
    Infrastructure -->|Issue| Services
  end
  Root["Offline root CA<br/>Independent custody"]
  Root -. Authorized subordinate signing .-> Identity
  Root -. Authorized subordinate signing .-> Infrastructure
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef controlHeading fill:#e2f3ed,stroke:#e2f3ed,color:#173f36
  classDef custody fill:#fff2d1,stroke:#926820,color:#584013
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  class Root custody
  class Services,Hosts services
  class Identity,Infrastructure control
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
  classDef tier0Heading fill:#c8c8c8,stroke:#c8c8c8,color:#262626
```
*Figure: Authorized subordinate signing; no network route. The offline root authorizes two sibling
issuers. Upward arrows represent certificate signing, so neither routine issuance nor shared root
trust grants access to the other issuer.*

These arrows represent certificate signing, not network connections. The directory
pair replicates one identity CA; it does not create an unrelated issuer per host.
External signing uses FreeIPA's two-phase CA installation interface. [1]
The infrastructure portal manages infrastructure-issuer records; sharing a root
does not combine FreeIPA's certificate inventory or administration with that portal.

<a id="offline-ceremony-design-view"></a>

[![OpenXPKI and FreeIPA subordinate requests, manual ORCA custody, and public-object publication](../../../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)](../../../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)

*Figure: The protected controller and ceremony custodian transfer each approved public CSR
to ORCA and return the matching signed chain. The labelled paths are manual material handoffs near the
offline boundary. The root and each issuer retain their own private key and history.*
The [native ceremony model](../../../../architecture/model/platform-services/trust/HomelabOfflineCertificateAuthority.sysml)
binds the reference authorities and the approval, signing and recipient checks. See the
[signing exchange sequence](#figure-root-signing-exchange) for order, separate issuer publication and
independent relying-party trust verification.
In SkyView, open [HomelabOfflineCertificateAuthority.sysml](../../../../architecture/model/platform-services/trust/HomelabOfflineCertificateAuthority.sysml)
and select **Trust | Offline CA ceremony**.

## Contents

- [Trust hierarchy](#trust-hierarchy)
- [Service boundaries](#service-boundaries)
- [Issuer readiness and recovery](#issuer-readiness-and-recovery)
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

## Issuer readiness and recovery

The [Stage 2 solution](../../../deployment/stage-02-trust/README.md#figure-1-offline-root-and-online-issuer)
uses a single infrastructure issuer. The four-host platform supplies resources for that VM.
Its local disks and the chosen key provider constrain where the original writer can restart.
An independent full clone gives the issuer a separate boot disk. It cannot reconstruct a
lost signing identity or the database of certificates already issued.

[![Commissioning, service use and recovery connected to the issuer readiness checks](../../../../architecture/generated/trust/CryptographicTrustHandoff.svg)](../../../../architecture/generated/trust/CryptographicTrustHandoff.svg)

**Issuer readiness.** Start with the three operator scenarios on the left. The central release
rule applies at first startup and after recovery. Follow the checks on the right to the
shared guest, the certificate a client actually sees and the retained issuer history.
In SkyView, open [CryptographicTrustVerificationCases.sysml](../../../../architecture/model/platform-services/trust/CryptographicTrustVerificationCases.sysml)
and select **Cryptographic Trust | Issuer readiness and recovery**.

| Operator goal | Evidence for the technical decision | When to withhold acceptance |
| --- | --- | --- |
| Commission the issuer | Match the usable signing key to the accepted infrastructure subordinate. Demonstrate separate root custody, startup without later services and recovery of the first local records. | A different issuer or provider supplied the observations, or the return or current evidence is missing. |
| Use the service | Exercise an allowed request and a refusal. Trace the delivered leaf through installation to the intended client. Check the trusted root, peer identity and current status independently. | A committed request lacks its required independent receipt. Keep the outcome pending and reconcile the same operation. |
| Restore the original issuer | Exclude the old writer. Recover its signing identity, issuance and revocation history. Time service return and restoration of protection from the same SLA start event. | A clean replacement has no original history, the original key is unavailable, or either milestone lacks evidence. |

Record each technical result against the [CA acceptance matrix](../../../operations/03-cryptography/certificate-authority.md#acceptance-evidence).
Then have the administrator walk the owner through an interrupted request and a lost guest.
The owner decides whether the access path, recovery time and manual duties are acceptable.
Retain this decision separately, including any conditions on operation.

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

```mermaid
%%{init: {"theme":"base","fontFamily":"Arial, sans-serif","themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px","actorBkg":"#edf0f3","actorBorder":"#697682","actorTextColor":"#293642","signalColor":"#627581","signalTextColor":"#1f2937","labelBoxBkgColor":"#fff2d1","labelBoxBorderColor":"#926820","labelTextColor":"#584013","loopTextColor":"#584013","noteBkgColor":"#fff2d1","noteBorderColor":"#926820","noteTextColor":"#584013"},"sequence":{"wrap":true,"actorMargin":32,"width":185,"messageMargin":18,"mirrorActors":false}}}%%
sequenceDiagram
  participant Issuer as Online issuer
  participant Custodian as Custodian
  participant Root as Offline root
  participant Publication as Public-object endpoint
  participant Client as Relying client
  rect rgb(252, 235, 220)
    Issuer->>Issuer: Keep private key locally, create public CSR
    Issuer-->>Custodian: Public CSR and recorded key hash
  end
  rect rgb(255, 242, 209)
    Custodian->>Root: Transfer and approve public CSR
    Root->>Root: Unlock original state, authorize signing
    Note over Root: Private root key stays offline
    Root-->>Custodian: Issuer certificate, root certificate / CRL
  end
  rect rgb(231, 240, 252)
    Custodian->>Issuer: Install signed issuer certificate and root trust
    Custodian->>Publication: Transfer public root certificate / CRL
    Issuer->>Publication: Publish issuer certificate / signed issuer CRL
    Custodian->>Client: Distribute accepted root trust and fingerprint
    Client->>Publication: Fetch public certificates / CRLs
    Publication-->>Client: Public certificates / signed CRLs
    Client->>Client: Verify trust and signatures
  end
```

*Figure: Offline authorization followed by public trust distribution. The custodian transfers
public requests/results; the arrows do not introduce a network route to the root. Both private
signing keys stay with their owners. An independently encrypted root backup is separate recovery
custody, not public key distribution.*

The reference maps these roles to ORCA, the protected controller and `ca-1`'s publication endpoint.
Issuer and publication are separate responsibilities even when they share that initial host.
The [second root visit](../../../deployment/stage-02-trust/procedures/offline-root.md#sign-a-subordinate)
supplies the signed issuer certificate; the deployment then publishes `root.cer` and `root.crl`.

### Routine online issuance


[![The infrastructure issuer supplies the approved issuer certificate and signed issuer CRL to the publication input](../../../../architecture/generated/trust/InfrastructureIssuerRoutinePublicObjects.svg)](../../../../architecture/generated/trust/InfrastructureIssuerRoutinePublicObjects.svg)

*Figure. OpenXPKI supplies the approved public issuer certificate and its signed issuer CRL to the
existing publication input. The arrows leave the `ca-1` frame and each names its OpenXPKI source
port. The allocation locates the read-only Apache endpoint on that same guest. This view covers
public-object supply. Signing custody, the offline root transfer and individual leaf enrollment
are shown in the broader trust figures.*
In SkyView, open [HomelabIssuerProductArchitecture.sysml](../../../../architecture/model/platform-services/trust/HomelabIssuerProductArchitecture.sysml)
and select **Trust | Routine issuer public objects**.

<a id="reference-routine-online-issuance"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":20,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  subgraph Authority["Tier 0"]
    direction LR
    Portal["Operator portal"]
    Bridge["Optional adapter<br/>Qualified integration"]
    Issuer["Issuance policy<br/>and lifecycle"]
    Keys["Signing provider<br/>Selected custody"]
    Records[("Issuer records")]
    Publication["Trust-object endpoint<br/>Certificates / CRLs"]
    Portal -->|Authorized workflow| Issuer
    Bridge -->|Authenticated RPC| Issuer
    Issuer -->|Permitted signing| Keys
    Issuer -->|Persist| Records
    Issuer -->|Publish signed objects| Publication
  end
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef custody fill:#fff2d1,stroke:#926820,color:#584013
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class Authority tier0
  class Portal,Issuer control
  class Bridge,Publication services
  class Keys custody
  class Records data
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
```
*Figure: Portal and adapter requests enter issuer policy from the left. The issuer uses its selected
key provider, retains records and publishes signed trust objects through separate output contracts.*

The placement view separates access from authority. The sequence below follows one
authorized leaf request; an operator portal and an automated adapter both reach
issuer policy through their selected interface. The adapter is optional, separately
qualified integration work, not an endpoint supplied by the baseline portal installer.


<a id="reference-routine-online-issuance-2"></a>

```mermaid
sequenceDiagram
  participant Client as Certificate consumer
  participant Entry as Portal or enrollment adapter
  participant Issuer as Infrastructure issuer
  participant Provider as Signing provider
  rect rgba(57, 115, 102, 0.12)
  Client->>Entry: Authenticated request and public-key CSR
  Entry->>Issuer: Request through authorized interface
  Issuer->>Issuer: Check identity, names, profile and required approval
  Issuer->>Provider: Sign using approved issuer key
  Provider-->>Issuer: Signature or explicit error
  Issuer->>Issuer: Retain issuance and workflow records
  Issuer-->>Entry: Issued certificate and chain, or failure
  Entry-->>Client: Enrollment result
  end
```
*Figure: The consumer receives a certificate only after issuer authorization and successful signing;
the root key is absent from this routine workflow.*

Each tier's enrollment clients contact the infrastructure issuer directly. Renewal
follows the selected enrollment contract; it does not grant broader names or profiles.
Verifiers retrieve published CA certificates and fresh certificate revocation lists
(CRLs) independently of this issuance exchange.
The [issuer product model](../../../../architecture/model/platform-services/trust/HomelabIssuerProductArchitecture.sysml)
traces the existing public issuer CA certificate and the signed issuer CRL into the public-object
publication input. The [publication operations guide](../../../operations/03-cryptography/certificate-authority.md#where-are-root-and-issuer-crls-served)
documents the configured delivery and independent reader checks.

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
changing issuance policy. See [installation inputs](../../../deployment/stage-02-trust/README.md#step-3-select-the-image-host-and-data-disk)
and [publication operations](../../../operations/03-cryptography/certificate-authority.md#where-are-root-and-issuer-crls-served).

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
authorized signing and CRL ceremonies. The [first visit and later signing](../../../deployment/stage-02-trust/procedures/offline-root.md)
and [routine recovery/maintenance](../../../operations/03-cryptography/offline-root.md) implement that boundary.

Separate the replaceable operating environment from the persistent signing identity. An approved
public live image can carry the tools; independent encrypted storage retains the root key, database
and CRL counters. Build updates without root custody attached, then reopen the same state offline.
The [ceremony environment](../../../deployment/stage-02-trust/procedures/ceremony-environment.md)
also separates hardware administration from ordinary deployment. A VM additionally trusts its
hypervisor; removing its NIC does not isolate it from host administrators.

The live image is a shared tool kit, not a shared signing identity. See
[the live-session lifecycle and separate unlock credentials](../../../deployment/stage-02-trust/procedures/ceremony-environment.md#understand-the-live-image)
before selecting custody. In the current ORCA wrapper the root key is an encrypted software key;
selecting an HSM for `ca-1` does not move the root key into that device.
The optional [FIDO2 disk-unlock path](../../../deployment/stage-02-trust/procedures/orca-disk-unlock.md)
adds token/PIN/touch to routine volume access while retaining independent passphrase recovery;
it does not change root-key authorization or signing-provider custody.

The reference uses OpenXPKI Community as the permanent infrastructure issuer and
portal, with local MariaDB state and clca for offline root ceremonies. FreeIPA retains its own identity CA
as the root's sibling issuer. HashiCorp Vault remains a secret service. These choices
realize the distinct roles in the trust hierarchy rather than replacing one another.

An existing independently operated CA, another qualified issuer or Enterprise native
ACME can satisfy the same outward contract. Selecting one changes the integration,
not tier ownership or root custody. The reference OS/package exception and Community
boundaries belong to the [issuer deployment contract](../../../deployment/stage-02-trust/procedures/issuer.md).
The [support map](../../implementation-support.md) records installer coverage;
[CA operations](../../../operations/03-cryptography/certificate-authority.md) owns maintenance evidence.

Follow [Cryptographic trust](../../../deployment/stage-02-trust/README.md) for installation
and [cryptographic trust operations](../../../operations/03-cryptography/README.md) for ongoing tasks.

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
