# Implementation capability references

The [SysML v2 architecture foundation](../../../architecture/README.md) owns current modeled design intent.
These retained chapters describe the existing deployment kit, implementation choices and alternatives.
They are supporting references, not a second authoritative architecture or a live-site inventory.
The embedded SkyView figures link to their native sources and name the saved views. Supporting
deployment references describe the exact commands, product choices and options.

[![Current Homelab system overall](../../../architecture/generated/HomelabSystemOverall.svg)](../../../architecture/generated/HomelabSystemOverall.svg)

*Figure: Tier-owned runtimes consume common execution, storage and network services. Controlled software
supply and independent offline custody cross separate boundaries.*
In SkyView, open [HomelabLogicalArchitecture.sysml](../../../architecture/models/HomelabLogicalArchitecture.sysml)
and select **Homelab | System overall — to-be logical foundation**.

[Follow a responsibility](../../../architecture/README.md#follow-a-responsibility) from this
system view into the owning design, behavior and reference deployment.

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
[Deployment](../../03-deployment/README.md); the design remains readable without following them.

<a id="foundational-capabilities"></a>
<a id="technical-domains"></a>
<a id="subsystem-design"></a>
<a id="capability-guides"></a>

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

The [capability index](../../06-paths/capabilities.md) connects each design to its
deployment and operating guide. Record local choices and completion in the project
architecture repository; the [decision log](../../07-decisions/README.md) retains
the reasons for changes to authority, interfaces or recovery.
