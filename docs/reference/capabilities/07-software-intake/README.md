# Software intake

> The [SysML v2 architecture](../../../../architecture/README.md) owns the reusable service boundary
> and selected deployment example. The implementation and verification references below record
> current behavior and remaining qualification.

Software intake gives connected hosts in every tier a controlled route to package
repositories, images and update sources. A policy proxy restricts destinations;
an HTTP cache reduces eligible repeated downloads. Neither function approves an
artifact or replaces a retained repository mirror.

## Connected proxy design

<a id="figure-software-intake-context"></a>

[![Connected proxy and update consumers](../../diagrams/legacy-model/SoftwareIntakeLogicalDesign.svg)](https://github.com/Rexus/homelab/blob/f69366a60e9c97d07e34c0b159f9cf1ca28b3915/architecture/generated/software-intake/SoftwareIntakeLogicalDesign.svg)

*Historical reference. The original logical view brings together update consumers, the shared listener, proxy/cache and approved external sources. The current SkyView view follows.*

[![Logical Software Intake boundary with update clients, shared listener, policy proxy, disposable cache and approved sources](../../../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg)](../../../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg)

*Figure: Separately owned update clients connect to the Tier 2 listener. The listener connects
to the policy proxy, which accesses approved sources and disposable response storage. The
connections show the access points in the [logical contract](../../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeLogicalArchitecture.sysml).
Clients retain responsibility for artifact verification and approval.*
In SkyView, open [HomelabLogicalArchitecture.sysml](../../../../architecture/model/HomelabLogicalArchitecture.sysml)
and select **Software Intake | Logical service boundary**.

Use the [Stage 1 reference pair](../../../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg)
to review the two cache guests, per-guest volumes and shared active-owner listener.

**Implementation reference:** requests target the proxy interface, not other Tier 2 services.
The [Squid policy template](../../../../tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2)
and [cache inputs](../../../../tier-2/ansible/group_vars/cache.yml.example) realize the proxy boundary.
Offline recovery supply remains outside this connected path.

The [implementation binding guide](../../../engineering/implementation-binding.md) records the current
connection to source files and the remaining model coverage. The legacy detailed intake model and
its results are retired; current implementation checks remain in `tests/`.

Firewall rules allow selected consumers to the proxy listener, deny direct WAN
bypass, and restrict the proxy's upstream access. Proxy ACLs combine source CIDRs,
destination domains and permitted ports. The reference is one common policy for
all permitted clients; a stricter Tier 0 policy needs a separately scoped endpoint
or approved mirror-only route, not a claim that one broad allow-list varies by tier.
Domain access is not repository-path, package or version approval. [1]

## Contents

- [Connected proxy design](#connected-proxy-design)
- [Cache request and response](#cache-request-and-response)
- [Supply choices](#supply-choices)
- [Transport and integrity](#transport-and-integrity)
- [Verification and publication](#verification-and-publication)
- [Authority and recovery](#authority-and-recovery)
- [Realization](#realization)
- [References](#references)

## Roles and obligations

[![Software Intake roles and the obligations they support](../../../../architecture/generated/software-intake/SoftwareIntakeObligations.svg)](../../../../architecture/generated/software-intake/SoftwareIntakeObligations.svg)

The proxy checks each request before it reuses a fresh, shareable HTTP response. Two clients
requesting the same eligible representation should cause one upstream fetch on a warm member.
The client still verifies authenticity. Network enforcement blocks bypass, and recovery uses
independently retained material. See the [verification cases](../../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml).
In SkyView, open [SoftwareIntakeRequirements.sysml](../../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml)
and select **Software Intake | Roles and obligations**.

<a id="figure-intake-use-case-coverage"></a>

[![Software maintenance and bootstrap retrieval goals with Squid checks](../../../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg)](../../../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg)

*Figure. Software maintenance uses controlled retrieval. The bootstrap Git checkout uses an
admitted CONNECT path. Separate checks cover encrypted relay and refusal at the Squid boundary.
Clients verify the source and publisher under their own policy.*
In SkyView, open [SoftwareIntakeUseCases.sysml](../../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeUseCases.sysml)
and select **Software Intake | Retrieval goals and proxy checks**.

The planned [bootstrap checkout verification](../../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) checks the
selected Stage 1 route and TLS peer, then compares the actual Git origin, ref and commit with the
reviewed kit revision. Signer acceptance requires a separately approved policy and evidence.

## Cache request and response

The client is any machine using approved software supply; it need not belong to
one tier or run a specific package manager. The transport determines what can be cached.
HTTPS CONNECT tunnels forward encrypted bytes and do not provide object caching or scanning.
The [native retrieval behavior](../../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeFunctionalArchitecture.sysml)
defines `HL-BEHAVIOR-CONNECT` and `HL-BEHAVIOR-HTTP`, including refusal and client verification.
The sequence figures preserve the ordering and branches. The
[Stage 1 realization](../../../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg)
identifies the Cache VIP and the installed-service roles in the selected reference.

### HTTPS tunnel


<a id="reference-https-tunnel"></a>

```mermaid
%%{init: {"fontFamily":"Arial, sans-serif","sequence":{"wrap":true,"width":180,"actorMargin":70,"messageMargin":32,"noteMargin":12}}}%%
sequenceDiagram
  autonumber
  participant P0 as Update client
  participant P1 as Policy proxy
  participant P2 as Approved source
  P0->>P1: CONNECT source:443
  P1->>P1: Check client, destination and port
  alt Allowed
    P1->>P2: Open permitted TCP connection
    alt Connection established
      P2-->>P1: Connection established
      P1-->>P0: 200 Connection Established
      P0->>P2: Authenticate source TLS through the tunnel
      alt Source TLS accepted
        Note over P0,P2: No payload caching, interception or scanning.
        P0->>P2: Fetch through client-to-source TLS
        P2-->>P0: Encrypted response through the tunnel
        P0->>P0: Verify trusted metadata / signatures
        alt Publisher verification passed
          P0->>P0: Accept verified content for use
        else Publisher verification failed
          P0->>P0: Reject content#59; stop before use
        end
      else Source TLS rejected
        P0->>P0: Stop before fetching software
      end
    else Connection failed
      P1-->>P0: Return tunnel failure
      P0->>P0: Stop retrieval
    end
  else Denied by policy
    P1-->>P0: Deny without a source connection
  end
```

*Figure: The proxy permits the connection; the client authenticates the source and verifies the software.
The client-to-source arrows describe the TLS exchange inside the established tunnel.*

### Cacheable HTTP


<a id="reference-cacheable-http"></a>

```mermaid
%%{init: {"fontFamily":"Arial, sans-serif","sequence":{"wrap":true,"width":180,"actorMargin":70,"messageMargin":32,"noteMargin":12}}}%%
sequenceDiagram
  autonumber
  participant P0 as Update client
  participant P1 as Policy proxy
  participant P2 as Approved source
  P0->>P1: HTTP repository request
  P1->>P1: Check client, destination and port
  alt Allowed
    P1->>P1: Look up eligible fresh content
    alt Fresh eligible cache hit
      P1-->>P0: Return cached response
    else Absent or requires revalidation
      P1->>P2: Fetch or conditionally revalidate
      alt Source available
        P2-->>P1: Content or freshness response
        P1->>P1: Apply cache and privacy rules
        P1-->>P0: Return response
      else Source unavailable
        P1->>P1: Observe source failure
        P1-->>P0: Return retrieval error without content
      end
    end
    alt Content received
      P0->>P0: Verify trusted metadata / signatures
      alt Verification passed
        P0->>P0: Accept verified content for use
      else Verification failed
        P0->>P0: Reject content#59; stop before use
      end
    else No content received
      P0->>P0: Stop retrieval without verifying content
    end
  else Denied by policy
    P1-->>P0: Deny without a cache lookup or source fetch
  end
```

*Figure: An allowed HTTP request can use a fresh object or revalidate it with the source.
Publisher verification remains the client's responsibility, including on a cache hit.*

A policy denial never becomes a cache lookup or source fetch. A cache hit saves a
transfer; it does not establish that the response is an approved release. [1][2]

## Supply choices

| Option | Function | Availability and approval boundary |
| --- | --- | --- |
| A: Policy proxy with HTTP cache | Restricted clients pull from selected reachable sources | Simple initial path; cache misses and HTTPS tunnels need the upstream source |
| B: Retained repository mirrors | Clients pull selected content from internal repositories; mirror synchronization can use A | Retention, signature checks and promotion belong to the mirror owner; Tier 1 owns authoritative shared mirrors |
| C: Offline distribution | Approved content is transferred into an isolated custody boundary | No proxy route across the air gap; content and verification material must already be present |

B is the stronger fit when Tier 0 must consume only retained, approved releases
without depending on live public repositories. Synchronization and promotion are
separate operations; downloading into a mirror does not itself approve a release.
An existing mirror is valid. The repository supplies A and an optional
[verified RPM/APT and artifact publication path](../../../deployment/stage-02-trust/step-15b-verified-intake.md)
for B. C still requires a prepared, independently verified offline supply bundle.

Restricted consumers use fixed publisher endpoints or retained internal repositories. Dynamic mirror
selection can direct a client to another operator's hostname, even when the discovery service is
permitted. Source selection and egress policy must therefore agree; a denied mirror is not a reason
to expand access automatically. Transport reachability and repository authenticity are separate checks.

## Transport and integrity

| Path | Design choice and limit |
| --- | --- |
| Explicit HTTP proxy to a public HTTPS source | CONNECT preserves client-to-source TLS; Squid cannot cache or inspect the encrypted payload [2] |
| Plain HTTP repository through the proxy | Eligible responses can be cached; freshness, metadata and package verification still apply |
| Internal HTTP mirror | An explicit option for isolated distribution of signed, non-sensitive content; no plaintext credentials, tokens or private artifacts |
| Transparent HTTP interception | A distinct routing/proxy mode, not supplied by the current explicit-proxy recipe |
| Transparent HTTPS interception | Requires a reviewed TLS-interception design and client trust changes to inspect/cache payloads; transparency alone does not decrypt TLS [2] |

Internal HTTP requires signature and trusted-metadata verification, controlled
network access and an accepted tampering/replay risk. Keep public-source TLS and
release verification; do not downgrade downloads merely to obtain cache hits.
Artifacts without adequate independent verification need protected transport.
Repository HTTP is not permission to disable TLS for Proxmox APIs, identity,
secrets or security-log submission.

## Verification and publication

| Control | Current path | Staged alternative |
| --- | --- | --- |
| Source access | Squid client/domain/port policy plus independently enforced firewall egress | Same controlled acquisition route |
| Authenticity | Consumer package signatures, trusted metadata and verified TLS; a downloaded hash needs a trusted origin | Verify publisher identity and content before publication, then verify again at consumption |
| Malware assessment | Not supplied by the proxy; CONNECT payloads remain encrypted | ClamAV on supported staged content, with explicit scan limits and current definitions |
| Vulnerability assessment | Separate from source access and authenticity | Trivy for supported images/SBOMs; risk-based promotion rather than rejecting every reported CVE |
| Retention | Cache objects are disposable; no approval history | Identified approved versions, separate quarantine and independently retained Tier 0 recovery supply |

The [artifact-verification design](01-verification.md) defines the optional staging,
quarantine and promotion boundary. Its native worker is an optional selected realization;
the Trivy/OCI extension is not installed by that worker.
The initial path remains the small proxy pair with native consumer verification.
A clean malware scan cannot establish a publisher's identity or prove the absence of malware. [3]

## Authority and recovery

Follow [operating without Tier 2](../../../operations/02-software-intake/README.md#operating-without-tier-2)
for the loss scenario, recovery inputs and conditions for restoring the route.

- Tier 2 owns the ordinary proxy/cache and its rebuildable data, not Tier 0 credentials.
- Tier 1 owns authoritative shared mirrors and artifact services, with scoped publication rights.
- Tier 0 authorizes and executes its updates. Higher tiers may supply approved bytes,
  never initiate privileged installations or gain management access through this path.
- A proxy setting is client configuration, not firewall enforcement or an update scheduler.
- Bootstrap and recovery retain approved tools, packages/images and verification material
  independent of the cache, mirrors, hosted identity and registries. Missing supply must
  fail closed, not silently enable direct Internet access.

## Realization

[![Approved clients reach the shared VIP and either Tier 2 cache guest](../../../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg)](../../../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg)

**Design view:** Approved Tier 1 and Tier 0 clients use the VIP on External edge.
The current owner forwards permitted requests to the approved source. Each Tier 2 guest
has its own cache disk. The tier frames show responsibility. The two NIC connections
show how the guests attach to the same network.
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Stage 1 | Cache solution**.

[Software intake](../../../deployment/stage-01-software-intake/README.md) deploys the
Tier 2 Squid/keepalived reference. Each consuming tier owns its local proxy inputs;
Shared supplies reusable package-manager and shell configuration.
[Proxmox update access](../../../operations/02-software-intake/host-updates.md) covers the
Tier 0 host integration; [cache operations](../../../operations/02-software-intake/README.md) covers the
proxy pair. [Artifact supply](../10-delivery/01-artifact-supply.md) covers registry
authority and distribution, not HTTP cache behavior.

## References

Sources checked 2026-11-10.

1. [Squid access controls](https://www.squid-cache.org/Doc/config/acl/)
2. [Squid HTTPS and CONNECT behavior](https://wiki.squid-cache.org/Features/HTTPS)
3. [ClamAV scanning scope](https://docs.clamav.net/manual/Usage/Scanning.html)
