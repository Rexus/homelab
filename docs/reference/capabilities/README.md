# Implementation capability references

The [SysML v2 architecture foundation](../../../architecture/README.md) owns current modeled design intent.
These retained chapters describe the existing deployment kit, implementation choices and alternatives.
They are supporting references, not a second authoritative architecture or a live-site inventory.
Their capability figures are implementation-owned illustrations unless listed in the generated-view manifest.

[![Current Homelab system overall](../../../architecture/generated/HomelabSystemOverall.svg)](../../../architecture/generated/HomelabSystemOverall.svg)

*System Overall shows how the tiered services use shared infrastructure and where security,
privacy and service management apply. The diagram describes the intended design.*
In SkyView, open [HomelabLogicalArchitecture.sysml](../../../architecture/model/HomelabLogicalArchitecture.sysml)
and select **Homelab | System overall — private cloud architecture**.

[Follow a responsibility](../../../architecture/README.md#follow-a-responsibility) from this
system view into the owning design, behavior and reference deployment. The
[NIST mapping](../../engineering/methodology.md#cloud-reference-architecture) explains what
evidence each service offering still needs.

Use the [engineering profile](../../engineering/methodology.md) and
[model-to-implementation bindings](../../engineering/implementation-binding.md) when changing a contract.

## Contents

- [Read to make a decision](#read-to-make-a-decision)
- [Capabilities](#capabilities)
- [How the platform works together](#how-the-platform-works-together)

## Read to make a decision

The first three chapters explain context, responsibility and the chosen realization:

1. [Private cloud model](01-background/README.md): what this platform provides and
   when local, public or hybrid hosting is appropriate.
2. [Organization and responsibilities](02-organization/README.md): who administers
   a service, who consumes it and how those boundaries survive shared hosting.
3. [Integrated reference platform](03-reference-platform.md): how the supplied
   Proxmox, Kubernetes and service implementations fit together. This retained implementation
   reference is broader than the currently modeled logical baseline.

Then follow the selected capability. Installation commands live in
[Deployment](../../deployment/README.md); the design remains readable without following them.

<a id="foundational-capabilities"></a>
<a id="technical-domains"></a>
<a id="subsystem-design"></a>
<a id="capability-guides"></a>

<a id="original-m054"></a>

## Capability placement by tier and network

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":18,"rankSpacing":24,"padding":12},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph T2["Tier 2"]
    direction LR
    Edge["Edge / DMZ<br/>Public entry / software intake<br/>Clients on a separate subnet"]
    Workloads["Application / Services<br/>Applications / development / labs"]
    Edge ~~~ Workloads
  end
  subgraph T1["Tier 1"]
    direction LR
    Publication["Edge / DMZ<br/>External runners / mirrors"]
    Delivery["Application / Services<br/>Source / builds / artifacts<br/>Delivery / workload management"]
    Analytics["Application / Services<br/>Observability / investigation"]
    Publication ~~~ Delivery ~~~ Analytics
  end
  subgraph T0["Tier 0"]
    direction TB
    subgraph Control["Control Services"]
      direction LR
      Infrastructure["Hosting / networks<br/>Storage / lifecycle<br/>Inventory"]
      Consumers["Identity provider<br/>SSO / secrets"]
      Evidence["Protected logging<br/>Independent health"]
      Authority["Directory authority<br/>Certificate issuance"]
      Consumers ~~~ Evidence ~~~ Authority ~~~ Infrastructure
    end
    Offline["Offline root and recovery custody<br/>Outside connected runtimes"]
    Control ~~~ Offline
  end
  T2 ~~~ T1 ~~~ T0
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef edge fill:#fce8ec,stroke:#9b4d67,color:#502638
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef custody fill:#fff2d1,stroke:#926820,color:#584013
  class Offline custody
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  class T1 tier1
  classDef tier2 fill:#f2f2f2,stroke:#a6a6a6,color:#404040
  class T2 tier2
  classDef zoneEdge fill:#fff0f3,stroke:#9b4d67,color:#502638
  class Edge,Publication zoneEdge
  classDef zoneServices fill:#e1eaf6,stroke:#4d719b,color:#203a5b
  class Workloads,Delivery,Analytics zoneServices
  classDef zoneControl fill:#c9e0d5,stroke:#397366,color:#173f36
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  class Control group
```

*Figure: The view groups capabilities by responsibility and network purpose. It locates client networks, edge and workload roles, shared services, Control and separately held custody.*

## Capabilities

Read these chapters from the foundation toward the services built on it, or enter
a particular chapter when the surrounding system is already familiar.
Zero trust and scalability constrain every capability; its design explains the
relevant authority, capacity and failure boundaries.

| Chapter | What it explains |
| --- | --- |
| 4. [Hosting](04-hosting/README.md) | Hosts, VMs, Kubernetes and Lab environments; runtimes and lifecycle control |
| 5. [Networking](05-networking/README.md) | How services communicate across protection boundaries |
| 6. [Data and storage](06-data/README.md) | How live state, file/object interfaces and recovery copies differ |
| 7. [Software intake](07-software-intake/README.md) | How external software reaches consumers through controlled sources |
| 8. [Cryptography and secrets](08-cryptography/README.md) | Cryptographic trust and Secrets: certificates, protected keys and credential custody |
| 9. [Identity](09-identity/README.md) | How users sign in and services authorize their requests |
| 10. [Delivery and development](10-delivery/README.md) | Development platform, reviewed code and builds, release orchestration, authorization and desired-state reconciliation |
| 11. [Operations and resilience](11-operations/README.md) | Protected logging, Observability, independent detection and recovery |

## How the platform works together

The communication examples sit beside the capability that owns the behavior.
Each starts with the participants, then follows the request or data to its dependencies:

- <a id="service-access"></a> [A user signs in](09-identity/README.md#service-access).
- <a id="application-delivery"></a> [A reviewed change reaches a runtime](10-delivery/README.md#application-delivery).
- <a id="infrastructure-changes"></a> [An authorized change reaches hosts and guests](04-hosting/02-provisioning.md#infrastructure-changes).
- <a id="certificate-and-secret-consumption"></a> [A service obtains certificates and credentials](08-cryptography/08-secrets.md#certificate-and-secret-consumption).
- <a id="data-visibility-and-recovery"></a> [State survives a service loss](11-operations/04-backup-recovery.md#recovery-boundaries).
- <a id="failure-boundaries"></a> [Monitoring survives the system it observes](11-operations/README.md#failure-boundaries).

The [capability index](../../paths/capabilities.md) connects each design to its
deployment and operating guide. Record local choices and completion in the project
architecture repository; the [decision log](../../decisions/README.md) retains
the reasons for changes to authority, interfaces or recovery.
