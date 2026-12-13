# Secret-service seal patterns

A seal protects the secret service's startup key material. It is separate from
offline root custody, the PKI signing provider, and application-secret authorization.
The reference product is Vault; alternative implementations need their own compatibility review.

For provider-backed seals, the secret service consumes the selected provider;
the reference HSM service starts independently of Vault. Hardware-backed key generation
and private-key operations use a [separate consumer integration](04-usb-hsm.md#authority-and-transport).

<a id="recommended-oss-architecture"></a>

## Seal placement

The selected runtime can be the Tier 0 cluster or a dedicated secret-service host.
The initial S1 reference keeps startup under custodian control without an online
seal-provider dependency.


<a id="reference-seal-placement"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":16,"rankSpacing":20,"padding":10,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph T0["Tier 0"]
    direction TB
    subgraph Runtime["Secret Service"]
      direction LR
      B["Secret service"]
      Data[("Persistent<br/>service state")]
      B -->|Persist| Data
    end
  end
  Custody["Offline recovery custody<br/>Independently held Shamir shares<br/>and recovery records"]
  Custody -. Authorized unseal / recovery .-> Runtime
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  classDef custody fill:#fff2d1,stroke:#926820,color:#584013
  class T0 tier0
  class Runtime runtime
  class B control
  class Data data
  class Custody custody
```
*Figure: S1 retains persistent service state and separately held unseal shares. The upward dashed
link supplies the secret service's unseal or recovery material, not an online provider connection.*

The service's persistent state and its unseal material have separate custody and
recovery responsibilities. A data restore still needs the selected startup material;
holding shares alone does not restore lost service data. The seal also does not
replace application authentication, access policy or audit. See the [protected service and
recovery contracts](../../../../architecture/models/HomelabCapabilityArchitecture.sysml)
for the startup and custody authorities shared by the VM and cluster options.

## Table of contents

- [Seal placement](#seal-placement)
- [Pattern choices](#pattern-choices)
- [Transit dependency](#transit-dependency)
- [Recovery contract](#recovery-contract)
- [Realization](#realization)
- [References](#references)

<a id="purpose"></a>
<a id="initial-deployment"></a>
<a id="day-1-position"></a>
<a id="community-edition-paths"></a>
<a id="candidate-devices"></a>
<a id="decision-rule"></a>

## Pattern choices

Select one startup contract for the main service. S2 and S3 replace the S1 unseal
path with a qualified provider dependency; they do not add signing authority.

| Pattern | Function | Consequence |
| --- | --- | --- |
| S1: Shamir | Authorized custodians supply unseal shares | Simple independent bootstrap; restart/recovery needs an operator process |
| S2: Transit | A separately recoverable service performs unseal cryptography for the main service | Adds a live dependency and a scoped credential; not native HSM seal [1] |
| S3: Native PKCS#11 | A supported implementation delegates seal operations to a compatible provider | Vault requires Enterprise for this feature; OpenBao documents a separate PKCS#11 path [2][3] |

S1 is the default reference. Both VM and Kubernetes installers expose S2 configuration;
S3 consumes a qualified licensed provider package/image and credential interface through
[the seal deployment option](../../../03-deployment/stage-06-secrets/step-1c-seal-integration.md).
These selections are not automatic upgrades applied by the existing role. Device
choice is independent: [key-protection options A-D](03-hsm-selection.md).

## Transit dependency

S2 moves routine unseal to an independent service A. The main service B uses a
scoped credential and verified provider connection; B's ordinary secret consumers
do not acquire that credential or direct authority over A.


<a id="reference-transit-dependency"></a>

```mermaid
sequenceDiagram
  participant B as Main secret service B
  participant A as Independent Transit A
  rect rgba(57, 115, 102, 0.12)
  A->>A: Start and recover independently of B
  B->>B: Load persistent state in sealed condition
  B->>A: Authorized seal operation over verified TLS
  A-->>B: Operation result or explicit failure
  B->>B: Unseal only after successful completion
  end
```
*Figure: Under S2, B's startup request travels to A on the right and its result returns to B.
A must already be usable through an independent startup and recovery path.*

[![Starting Vault and independent Transit provider](../../../../architecture/generated/control-services/VaultTransitUnsealRealization.svg)](../../../../architecture/generated/control-services/VaultTransitUnsealRealization.svg)

**Design view:** Under S2, the restarting Vault depends on an independently recoverable provider.
It verifies the provider identity and uses a credential scoped to the named key. It unseals
only after the matching operation succeeds. Recovery keeps the original provider key and the
consumer's original state available separately.
In SkyView, open [VaultTransitUnsealRealization.sysml](../../../../architecture/models/control-services/VaultTransitUnsealRealization.sysml)
and select **Vault | Independent Transit unseal alternative**.

A has a narrowly scoped purpose, audit and independent recovery. B's restart
depends on A under S2, so A cannot depend on B's secrets or unavailable hosted platform.
Hardware protecting A's recovery material is a proposed custody integration;
the repository does not implement it.

<a id="benefits"></a>
<a id="what-this-gives-you"></a>
<a id="limitations"></a>
<a id="what-this-does-not-give-you"></a>

S2 can remove routine manual unseal of B, but does not make B's barrier key
HSM-wrapped or give Vault Community Edition Enterprise seal wrapping.
The actual seal and recovery guarantees depend on the selected implementation. [1][2]

<a id="maturity-and-recovery"></a>

## Recovery contract

Seal dependencies and custodians are explicit. The design defines startup behavior
when the provider is unavailable, independent recovery material, credential ownership
and supported data restoration. A seal change requires a separate migration and
rollback plan in deployment; it is not an automatic consequence of service maturity.

Root CA custody is not the secret-service seal. An offline backup of an online
key does not become a root CA, and HSM presence alone proves neither recovery nor compliance.

<a id="read-more"></a>

## Realization

[The Secrets stage](../../../03-deployment/stage-06-secrets/README.md#step-1-deploy-the-secret-service) integrates the
secret service using [the selected seal procedure](../../../03-deployment/stage-06-secrets/step-1c-seal-integration.md).
Administration owns subsequent recovery and rotation; architecture records the
dependency and custody contract.

## References

Sources checked 2026-10-08.

1. [HashiCorp Transit seal](https://developer.hashicorp.com/vault/docs/configuration/seal/transit)
2. [HashiCorp PKCS#11 seal](https://developer.hashicorp.com/vault/docs/configuration/seal/pkcs11)
3. [OpenBao PKCS#11 seal](https://openbao.org/docs/configuration/seal/pkcs11/)
