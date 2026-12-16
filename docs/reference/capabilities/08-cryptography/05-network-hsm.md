# Network HSM design

Option D from [key protection](03-hsm-selection.md) separates the cryptographic
provider from issuer/signing hosts. Authorized clients access selected appliance
partitions through the vendor's supported client and transport.

## Components and boundaries


<a id="reference-components-and-boundaries"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":16,"rankSpacing":20,"padding":10,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph T0["Tier 0"]
    direction TB
    subgraph Connected["Authorized online key path"]
      direction LR
      subgraph Runtime["Authorized service runtime"]
        direction TB
        Consumers["Issuer / signing service"]
        Client["Vendor client /<br/>partition identity"]
        Consumers -->|Key operation| Client
      end
      subgraph Appliances["HSM Partitions"]
        direction TB
        H1["Private appliance<br/>Selected HSM partition"]
        H2["Optional vendor HA member"]
        H1 ~~~ H2
      end
      Runtime -->|Vendor client access| Appliances
    end
    Admin["Offline recovery custody / separate administration<br/>Approved backups, wrapping and domain material"]
    Connected ~~~ Admin
  end
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  classDef replicas fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef custody fill:#fff2d1,stroke:#926820,color:#584013
  class T0 tier0
  class Connected group
  class Runtime runtime
  class Appliances replicas
  class Consumers,Client control
  class H1,H2,Admin custody
```
*Figure: A service uses a vendor client to reach its authorized partition on the right.
An optional HA member belongs to the selected vendor model; offline recovery remains separate.*

Read the path from service to client to partition. The application requests an
approved key operation; its configured client authenticates to the selected partition.
Network reachability permits a connection, while client and partition policy determine
which keys and operations it may use. Administration and recovery use separately
controlled authority rather than the application's ordinary credentials.

[![Optional network HSM issuer path, separate administration and offline recovery](../../../../architecture/generated/trust/NetworkHsmIssuerRealization.svg)](../../../../architecture/generated/trust/NetworkHsmIssuerRealization.svg)

**Design view:** If selected, the existing OpenXPKI issuer uses an enrolled vendor PKCS#11
client to reach its authorized partition on a private appliance. Routine key access,
appliance administration and independent offline recovery have separate authority.
Any vendor HA members require qualification on the selected product.
In SkyView, open [NetworkHsmIssuerRealization.sysml](../../../../architecture/model/platform-services/trust/NetworkHsmIssuerRealization.sysml)
and select **Trust | Optional network HSM issuer path**.

## Contents

- [Components and boundaries](#components-and-boundaries)
- [Client and partition authority](#client-and-partition-authority)
- [Failure and recovery contract](#failure-and-recovery-contract)
- [References](#references)

## Client and partition authority

A network appliance brings its own client libraries, connection trust, partition
ownership, recovery media and failover mechanism. Luna, for example, provides client HA groups over
compatible partitions; synchronization has product-specific conditions. [1]

| Design concern | Required property |
| --- | --- |
| Consumer access | Only approved clients and key operations; network reachability is not authorization |
| Administration | Separate management and custody permissions, owned by Tier 0 for platform-wide keys |
| Availability | Selected failure domains and vendor-supported replication/HA behavior |
| Recovery | Independent approved backups and wrapping/domain material; HA is not backup |
| Offline root | Separate custody; an online partition is not an air-gapped root |

An existing enterprise HSM can satisfy this design without creating USB gateway
VMs. Physical/network appliance provisioning is not implemented by the repository.
Cloud-hosted providers require the separately assessed
[external key-custody boundary](../01-background/02-key-custody.md).

<a id="maturity-and-realization"></a>

## Failure and recovery contract

The selected application must support its partition's mechanisms and access model.
The design specifies behavior for member/client loss, rejected operations and
independent restore. No certification is inferred from the word HSM.

The optional member in the figure improves availability only under that qualified
contract. Key-provider availability does not recover the issuer's records or a signing
application's state. Conversely, restoring application state is insufficient when its
original key identity or partition credentials are unavailable. The recovery set must
cover both sides independently of the failed service.

The [network HSM procedure](../../../deployment/stage-02-trust/step-1c-network-hsm.md)
owns installation and acceptance steps.

## References

1. [Thales Luna redundancy and reliability](https://thalesdocs.com/gphsm/luna/7/docs/network/Content/Product_Overview/redundancy_and_reliability.htm) (checked 2026-10-08)
