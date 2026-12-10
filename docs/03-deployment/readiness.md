# Deployment readiness

Deployment adds and verifies capabilities in stages against a selected
[platform architecture](../08-reference/capabilities/README.md) and its
[domain designs](../08-reference/capabilities/README.md#foundational-capabilities).
Readiness describes what has been implemented and demonstrated, not a new architecture.

## Table of contents

- [Stages and readiness](#stages-and-readiness)
- [Readiness levels](#readiness-levels)
- [Capability evidence](#capability-evidence)
- [Project records](#project-records)

<a id="purpose"></a>
<a id="how-to-read-this-path"></a>
<a id="three-dimensions"></a>
<a id="system-states"></a>
<a id="dependency-order"></a>

## Stages and readiness

The [stage index](README.md#deployment-stages) owns the rollout sequence and links
each procedure to its design. A stage identifies work and dependencies; readiness
records the evidence for an individual capability. A later stage does not make
all preceding services highly available or ready for production.

A design variant changes the arrangement of components. Software custody, USB
devices and network HSMs are alternatives, not readiness levels. Existing services
can satisfy prerequisites after their interfaces and recovery have been verified.

<a id="maturity-levels"></a>

## Readiness levels

Apply these levels independently to each deployed capability. The selected design
defines its required guarantees; deployment records whether they have been met.
These levels describe project acceptance. They do not indicate that the kit supplies
an installer: check [implementation coverage](../08-reference/implementation-support.md#stage-coverage) separately.

| Level | Deployment status | Required evidence |
| --- | --- | --- |
| 0: Defined | Design, owner, dependencies and variant are selected | Reviewed design and acceptance criteria |
| 1: Usable | The interface serves approved consumers | Functional, access-boundary and basic recovery checks |
| 2: Assured | Selected availability, isolation and recovery requirements are demonstrated | Failure tests, restore evidence and maintained operating procedures |

Hardware expense, node count and successful VM creation do not establish a level.

<a id="capability-groups"></a>
<a id="platform-preparation"></a>
<a id="shared-services"></a>
<a id="system-control"></a>
<a id="recovery"></a>
<a id="application-platform"></a>
<a id="security-and-cryptography"></a>
<a id="subsystem-evolution"></a>

<a id="subsystem-evidence"></a>

## Capability evidence

| Capability | First integration | Evidence for acceptance |
| --- | --- | --- |
| Foundation | Hosts, networks, storage, bootstrap and templates | Approved guests and APIs work; selected node/storage failures and independent restore are tested |
| Software intake | Stage 1; later retained repositories and OCI extension | Approved pulls, denied bypass/destinations, actual cache behavior, retained content and independent recovery |
| Cryptographic trust | Stage 2 and selected key custody | Authorized and denied signing, state/session correctness, selected host/device loss and partition behavior, tier independence and offline restore |
| Protected logging | Stage 3; sources added with each tier | Numbered-event accounting, declared durable checkpoint, receiver/host loss, selected NAS-custody or retention-lock checks, segmented reads and independent restore |
| Kubernetes | Stage 4; later tier-local cluster deployments | Expected nodes, endpoint, add-on/audit gates and independent original-state recovery are accepted before applications |
| Identity | Stage 5 and service-specific access integration | Replication, scoped federation, denied access, replica/IdP loss and lost-credential recovery |
| Secrets | Stage 6: secret custody, control tools and independent monitoring | Authorized and denied access, audit and recovery; required failures produce alerts without the observed cluster, Tier 1 or normal SSO |
| Delivery | Stage 7 | Scoped publication/pulls, promotion, rollback, endpoint failover and recovery artifacts |
| Observability | Stage 8: infrastructure diagnostics and separate Tier 1 signal workloads | Netdata source coverage, selected backend availability, scoped queries, approved copies and tested replay/restore |
| Development platform | Stage 9 | SSO, external data restore, ephemeral job isolation, exact Vault claims, original-state handover and independent CI outage recovery |
| Lab environments | Stage 10 | Scoped runtime/application isolation, bounded sizing, unique resource/state allocations, restricted credentials and tested operator deletion/recovery; automatic allocation/expiry only when separately selected and implemented |

The directory and identity provider, or issuer and seal provider, may have different readiness.
Each stage records acceptance and operational handover; later stages do not postpone basic protection and
backups until the end of deployment.

<a id="variants-and-existing-services"></a>

## Project records

Project architecture records the chosen design and required properties.
Project deployment records current readiness, outstanding work, selected procedures
and acceptance evidence. Administration keeps recurring verification and recovery
records. A failed requirement can block acceptance without changing the architecture.

### Site approvals

Record these decisions in the generated project's owned architecture/deployment records
before applying the affected stage. Example values and unchecked acceptance inputs are not approvals.

| Decision | Required record |
| --- | --- |
| Resource and failure budget | Physical hosts, RAM/CPU/storage headroom, placement and shared failure dependencies |
| Network and access | VMIDs/IPs/VLANs, DNS/time, independent API endpoints, gateway/host/workload rules and privileged entry |
| Persistence | Qualified CSI/NAS interfaces, database/object storage, capacity and storage-failure assumptions |
| Recovery | Per-capability RPO/RTO, encrypted off-host backups, original state/ignored inputs, keys and clean-target restore procedure |
| Logging custody | Bounded-loss intake, trusted NAS administrators or selected retention locks, scope approvals and independent backup ownership |
| Delivery | Explicit Argo CD or Spinnaker selection, accepted targets/sources and one release owner |
| Infrastructure CI | Dedicated project's direct-CI trust extends Tier 0 authority to GitLab and its control/hosting administrators |
| Release acceptance | Reviewed tool/provider/chart versions and offline results; separate live installation, denial, failure and restore records |

For an existing service, record its owner and verified interface instead of
creating duplicate resources or state. A separate isolated instance requires an
explicit design decision. An alternative without supplied automation remains
project integration work; see the [support map](../08-reference/implementation-support.md).
