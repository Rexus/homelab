# Availability, failover and scaling

Availability is a property of the complete service path: clients, routing, running members,
data and their dependencies. More capacity and more copies help in different ways; neither
alone establishes high availability (HA).

<a id="figure-availability-cases"></a>

![Planned migration, VM restart and application failover shown before, during and after a change](../../diagrams/availability-cases.svg)

*Figure 1: Read each independent example left to right. Live migration transfers execution from a
healthy source. VM HA waits for safe fencing, then boots the same guest from accessible disks.
Application failover directs requests to a member that was already running. Only the source and
destination hosts are shown, not a complete cluster or quorum topology. The application remains
degraded until its failed member is repaired and any required data synchronization completes.* [1][2]

[Availability scenarios and acceptance cases](../../../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
connect these three mechanisms to the shared Proxmox provider, fenced guest restart and service
recovery. The linked cases retain each mechanism's specific evidence and timing scope.

[![Native live migration, fenced restart and application failover cases](../../../../architecture/generated/resilience/PlatformAvailabilityMechanisms.svg)](../../../../architecture/generated/resilience/PlatformAvailabilityMechanisms.svg)

*Figure. Each scenario references the provider it depends on. Planned migration transfers one
running guest. A fenced recovery restarts the original guest with its available resources.
Application failover serves requests from members that are already running.*
In SkyView, open [PlatformAvailabilityScenarios.sysml](../../../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
and select **Availability | Live migration, fenced restart and service failover**.

<a id="availability-behavior-views"></a>

The focused checks show what to observe before, during and after each mechanism.

[![Qualification order for a planned live migration](../../../../architecture/generated/resilience/PlatformPlannedLiveMigration.svg)](../../../../architecture/generated/resilience/PlatformPlannedLiveMigration.svg)

*Figure. Record the original VM and destination, transfer execution while the source runs, and verify
the same VMID, one active guest and its service after the switch.*
In SkyView, open [PlatformAvailabilityScenarios.sysml](../../../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
and select **Availability | Planned live migration**.

[![Qualification order for a fenced restart of an existing guest](../../../../architecture/generated/resilience/PlatformFencedVmRestart.svg)](../../../../architecture/generated/resilience/PlatformFencedVmRestart.svg)

*Figure. Establish a confirmed fence and verify the eligible survivor can access the original disks.
Then boot one instance of the same guest and check service recovery.*
In SkyView, open [PlatformAvailabilityScenarios.sysml](../../../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
and select **Availability | Fenced VM restart**.

[![Qualification order for failover to a running Control member](../../../../architecture/generated/resilience/PlatformRunningMemberFailover.svg)](../../../../architecture/generated/resilience/PlatformRunningMemberFailover.svg)

*Figure. Observe the existing endpoint and independent members, qualify the surviving backend,
and retry through the same endpoint while the service runs with degraded membership.*
In SkyView, open [PlatformAvailabilityScenarios.sysml](../../../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
and select **Availability | Running-member failover**.

## Contents

- [What each mechanism provides](#what-each-mechanism-provides)
- [What happens during a failure](#what-happens-during-a-failure)
- [How scaling changes the failure budget](#how-scaling-changes-the-failure-budget)
  - [Balance independent VM pairs](#balance-independent-vm-pairs)
  - [Check the whole workload](#check-the-whole-workload)
  - [Size the surviving hardware](#size-the-surviving-hardware)
- [Two scheduling layers](#two-scheduling-layers)
- [Choose protection for the service](#choose-protection-for-the-service)
- [Deployment and operation](#deployment-and-operation)
- [References](#references)

## What each mechanism provides

Name the protected layer and behavior. **Automatic VM restart (Proxmox HA)** recovers the guest
with a boot interruption. **Application-level HA** uses independently running members and
service-aware routing or failover. Accept either against the service's measured outage/data target;
the Proxmox feature name alone makes no claim of continuous application service. [2]

| Term | What changes | What still needs a design |
| --- | --- | --- |
| Redundancy | An additional component, path or copy exists | Independence, selection, current data and enough surviving capacity |
| High availability | A service can continue or recover automatically within its accepted outage target | Detection, routing, safe ownership, data consistency and tested failure handling |
| Failover | Responsibility or requests move to a surviving component | Which failures trigger it, how quickly it happens and whether clients retry |
| Live migration | One running guest changes physical host during planned work | Compatible hosts/devices, usable disks, network and migration bandwidth |
| Automatic VM restart (Proxmox HA) | The same guest boots on an eligible survivor after safe host-loss handling | Cluster quorum/fencing, accessible disks and placement/capacity |
| Replication | Selected state is copied to another member or storage location | Synchronous/asynchronous guarantees, lag, corruption/deletion propagation and promotion |
| Backup and restore | Retained independent data is restored to a recovery target | Restore time, recovery point, compatible configuration and keys |

HA does not mean zero downtime. A restarted VM has lost its in-memory execution; the operating
system and application must recover. A healthy replica may shorten interruption, but client
timeouts and routing still matter. A backup solves a different failure class, including loss or
corruption replicated to the live copies. [1][2]

| Serving model | Before failure | During recovery |
| --- | --- | --- |
| Active-active | Multiple members serve requests | Surviving members carry the accepted load; routing, clients and consistent state still matter |
| Active-passive | One member serves; another is ready to take over | Detection and promotion/switchover can interrupt service |
| Restart-based recovery | One instance runs; capacity exists elsewhere | Detection, fencing, boot and application recovery interrupt service |

Active-active and active-passive are both established HA models. Choose by the required service
behavior and measured interruption, rather than treating either label as an availability guarantee. [5]

## What happens during a failure

### Planned host maintenance

Tier 0 needs to [service any one host](../../../../architecture/model/HomelabSystemSpecification.sysml)
while keeping the platform highly available. The
[ordinary HA selection](../../../../architecture/model/configurations/ThreeHostBaseline.sysml)
starts with three independent hosts. [Planned maintenance](../../../../architecture/model/resilience/HomelabRecoveryRequirements.sysml)
must leave at least three available, so the minimum starting population is **four**.
Count only healthy physical hosts eligible for the workload. Any host can take a turn
under maintenance without reserving a dedicated spare.

| Eligible hosts before the drain | Hosts left after one drain | Population check |
| --- | --- | --- |
| 3 | 2 | Refuse. Only the redundant population remains. |
| 4 | 3 | Minimum candidate for maintenance with HA |
| 5, 10 or 100 | 4, 9 or 99 | The existing pool meets the minimum. No extra server is required by this rule. |

**Quorum is a separate check.** With four Proxmox nodes voting once each, a majority
requires three votes. One offline host leaves three. A further loss leaves two, so this
voting arrangement cannot preserve cluster quorum through that failure. Refuse the drain
unless the site's voting design covers both absences. An independent external vote needs
its own qualification and supplies no guest capacity. [6]

**Check the storage requirement before buying another host.** The
[four-, five- and six-host comparison](../../../engineering/workload-capacity.md#compare-maintenance-topologies)
keeps the same three VM pairs. With two hosts absent, preserving two copies for I/O
requires at least four host-separated copies. Five storage hosts suffice in this
example when space for all four copies is required at first failed-host return
with the drain still excluded. Requiring that space before any return needs six.
Both variants need three independent manager hosts to leave one through either
loss order. A manager pair fails both orders. Verify continuous service separately.

**Check the whole workload.** In [Figure 1](#figure-availability-cases), live migration
transfers one VM between healthy hosts. It creates no replica. Account for local devices,
storage, network access and hard placement rules before moving any guest. [1]

For the [three independent VM pairs](#balance-independent-vm-pairs), two equal VM slots on each
of four hosts suffice to evacuate one host onto the other three. A further host loss
leaves only four slots for six VMs. Restoring all six while keeping peers apart requires
three slots on each survivor. The [placement check](../../../engineering/implementation-binding.md#screen-a-maintenance-window)
uses equal slots. [Check the whole workload](#check-the-whole-workload) against actual
resource demands and possible destinations for every target and subsequent loss.

**An unexpected loss interrupts maintenance.** For the minimum pool, **4 → 3 → 2 → 3 → 4**
means drain one host, lose a different host, recover the failed host first, then return
the maintenance target. At two, suspend planned work and follow the SLA recovery plan.
Check actual service and quorum before relying on either.

For any starting population `N`, [resume the same window](../../../operations/01-hosting/proxmox-ha.md#interrupted-host-maintenance)
only after restoring and requalifying the `N − 1` hosts outside maintenance and confirming
authorization to resume. A ten-host pool must recover from eight to nine before work resumes.
Verify all ten and full protection before [draining another host](../../../operations/01-hosting/proxmox-ha.md#node-maintenance).
A planned change never substitutes for an authorized host-loss test.

### Unexpected host loss

The [native recovery requirements](../../../../architecture/model/resilience/HomelabRecoveryRequirements.sysml) distinguish host-loss recovery, accepted writer authority and independent restore. The sequence below describes the fenced VM restart path.

The second row requires a decision about safe ownership before a restart. Starting the same
disk on two uncontrolled writers risks corruption; an unreachable host is not proof it stopped. [2]


<a id="reference-unexpected-host-loss"></a>

```mermaid
%%{init: {"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif","sequence":{"actorFontSize":14,"messageFontSize":14,"noteFontSize":14}}}%%
sequenceDiagram
  participant Client as Client
  participant Source as Source host
  participant HA as HA controller
  participant Target as Eligible survivor
  Client->>Source: Service request
  Note over Source: Host becomes unavailable
  HA->>HA: Retain quorum and establish fencing
  HA->>HA: Check rules, capacity and disks
  HA->>Target: Start the existing guest
  Target->>Target: Boot and recover application
  Client->>Target: Retry through accepted endpoint
```

*Figure 2: Recovery has a detection/fencing interval and a boot/application interval.
The controller waits when safe ownership or placement cannot be established. The timeline
illustrates responsibilities, not fixed timings or an application-health check by the hypervisor.* [2]

### Application member loss

The third row uses independently running members and an application-aware selection mechanism.
A failed process inside a running VM may need this layer even when host HA sees a healthy guest.
Examples here include directory client endpoint failover, a single-owner cache VIP and a
database leader election. Their data and failover contracts differ; a VIP does not replicate data.

For a majority-based service, three voting members need two to agree and tolerate one member loss.
Placing all three on one physical host loses that protection in one failure. Five voters require
three votes and can tolerate two member failures; adding a fourth to three does not increase
that failure tolerance. [3]

## How scaling changes the failure budget

Read the [VM sizes and host-capacity view](01-runtime.md#scaling-and-host-capacity) first when sizing.
Availability adds a second question: **does the required service still fit after the selected loss?**

| Change | Capacity effect | Availability effect to check |
| --- | --- | --- |
| Larger VM: vertical scaling | More CPU/RAM in one instance | It must fit on an individual eligible survivor; it remains one instance |
| More application members: horizontal scaling | More serving or voting members | Members need independent placement, routing and the native data/quorum protocol |
| More worker VMs | More Kubernetes scheduling capacity | They must not all fail with one physical host; pods still need placement constraints |
| More physical hosts | More capacity and possible failure domains | Network, storage, power and eligibility must make that capacity usable |
| Automatic rebalancing | Moves existing guests to redistribute load | It creates no capacity or replicas and must respect the failure-domain design |

For N+1 host tolerance, reserve enough usable capacity after one host is unavailable. Budget
host/storage overhead and growth as well as guests. Free RAM distributed across several hosts
cannot accommodate a VM too large for each host. Growth consumes the same reserve used for
recovery; revisit the failure test after resizing or adding members.

### Balance independent VM pairs

Suppose three independent functions each need two VMs and can serve with one healthy
member. Give each function its own **Keep Separate** rule. The scheduler may place VMs
from different groups together. It must keep peers on distinct physical servers.
One rule across all six VMs would require six eligible servers.

Assume equally sized VMs and three independent, equally capable hosts. There are
`3 × 2 / 2 = 3` distinct ways to choose two hosts. Using each combination once places
`6 / 3 = 2` VMs on each host. The table shows the result of the
[automated placement check](../../../engineering/implementation-binding.md#verify-multiple-protected-pairs).
Evaluate actual placements against the constraints even when the scheduler chooses other hosts.

| Group | Separate initial hosts | After losing `pve01` | Eligible restart with peers kept apart |
| --- | --- | --- | --- |
| Pair 1 | `pve01`, `pve02` | One member on `pve02` | `pve03` |
| Pair 2 | `pve03`, `pve01` | One member on `pve03` | `pve02` |
| Pair 3 | `pve02`, `pve03` | Both members remain | None needed |

**Survival.** Losing any host removes one member from each of two pairs. All three
functions retain a member. Verify that each survivor can carry its load, reach its data
and serve its clients. Checking only the total VM count per host could hide a pair placed together.

**Restart capacity.** Restoring six VMs across two survivors requires three VM slots
on each. Reserve one spare slot per host before the failure. If both remaining spares
were on `pve02`, pair 1 could not use either because its peer already runs there.
Check eligibility, CPU, memory, network access and every required disk for all affected guests.
Withhold restart until fencing and safe ownership are confirmed.

**Requalification.** Even after all pairs are running, the two-host cluster has lost
its HA status. Restore the host population, recheck quorum, placement and capacity, and
verify each service again. Record [service return and restored protection](../../../operations/06-resilience/recovery/README.md#plan-for-every-failure)
against their separate SLA deadlines.

### Check the whole workload

Suppose two VMs each need 6 GiB of memory after a host fails. Their only eligible
destination has 8 GiB free. Each VM fits alone, but restarting both needs 12 GiB.
Evaluate all groups and standalone guests together on the exact physical servers
selected for the site.

[![The topology decision connects the selected hosts to placement and recovery checks](../../../../architecture/generated/platform/hosting/CombinedWorkloadCapacity.svg)](../../../../architecture/generated/platform/hosting/CombinedWorkloadCapacity.svg)

*Figure. Follow the operating choice across the top to the verification case. Below,
the same topology definition supports the three-host HA minimum and the four-host
maintenance minimum. Larger pools use their actual membership.*
In SkyView, open [PlatformConfiguration.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml)
and select **Shared Platform | Select topology and check workload capacity**.

Start with a trusted, complete inventory and a refreshed Terraform plan. Include
unchanged VMs and workloads managed by other deployments. Subtract protected reserves
before allocating CPU, memory and disk space. Charge each disk to its backing store
and count shared capacity once. Every destination needs the guest's networks and
access to all required storage, including any EFI, TPM and initialization volumes.

| Scenario | What must fit together |
| --- | --- |
| Healthy pool | All VMs fit on their selected hosts with peer separation and reserves intact. |
| Unexpected host losses | For every combination up to the SLA loss budget, surviving members meet service and voting thresholds before restart. All required restarts fit together. |
| Maintenance with HA | For each target, find one evacuation that works for every covered combination of further losses. Restart destinations may vary with the loss. |

For a one-host loss budget, after draining `pve04` test the loss of `pve01`, `pve02` and `pve03`
separately from **the same evacuated placement**. The operator must choose where to
move guests before knowing which host might fail.

The [combined workload check](../../../engineering/workload-capacity.md) automatically
checks that Talos control-plane voters occupy separate physical hosts. Workers consume
capacity independently of the voter count. Verify Proxmox, storage and application
quorum separately. Even four hosts can fail the [maintenance checks](#planned-host-maintenance)
because of voting, placement or storage constraints.

Withhold approval on incomplete evidence or an inconclusive search. A feasible placement
still requires [live checks](../../../operations/01-hosting/proxmox-ha.md#node-maintenance)
of actual moves, provider health and service continuity.

### Size the surviving hardware

Start with the [shared VM sizes](../../../../shared/config/guest-sizes.json) and each
deployment's effective overrides. For example, a `small-mem` VM with one socket uses
2 vCPUs and 8 GiB of memory. A pair with a 30 GiB boot disk and a 250 GiB data disk
per member needs 4 vCPUs, 16 GiB of memory and 560 GiB of logical disk space.
Count each deployed VM once. Exclude its source template from VM demand and reserve
space separately for stored images.

[![VM demand, surviving host budgets and the checks for continued service](../../../../architecture/generated/platform/hosting/SurvivingHardware.svg)](../../../../architecture/generated/platform/hosting/SurvivingHardware.svg)

*Figure. Compare the workload and its expected growth with the hardware left after
the selected losses. Check voting and data availability independently of free space.*
In SkyView, open [PlatformConfiguration.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml) and select **Shared Platform | Size the surviving hardware**.

If the SLA requires survival of two simultaneous host failures, evaluate each single
loss and each pair. A maintenance window also removes its target before those checks.
Size each destination separately. An idle server cannot help a VM that cannot reach
its disks or network from that server.

The [private hardware inventory](../../../engineering/workload-capacity.md#capture-the-physical-inventory)
can compare each selected server with physical observations. Match the asset and its
devices before crediting its online cores, usable memory or storage. A matching port
still needs a working path to each required network.

The following are Homelab planning choices. Record the approved growth allowance,
reserves and peak-load evidence with the [workload assessment](../../../engineering/workload-capacity.md).

| Resource | Check on the surviving hardware |
| --- | --- |
| CPU | Multiply cores per socket by sockets for each VM. Limit total vCPUs by both the allocation cap and the peak-load target. |
| Memory | Allow no overcommit. Dedicated memory plus growth must fit physical RAM after platform reserves. |
| Storage | Include growth on each backing store. For replicated Ceph, budget all copies and leave 20% of capacity free after reserves. |

For example, a 200% allocation cap permits at most two vCPUs per available physical
core. With an 80% utilization target and a measured peak of 40% per vCPU, the
load limit is also two (`80 / 40`). Without site evidence, assume 100% peak.
Ten available cores then support eight vCPUs at that target, even though the
allocation cap alone would permit twenty.

**Voting.** Keep the configured vote count fixed for each cluster and service.
Meet a strict majority or the configured higher threshold. Five voters can retain
a three-vote majority after losing two. Five hosts with only three voters can lose
two voters and be left with one. A nonvoting host supplies no replacement vote.
Count an independent witness only in its qualified domain while reachable.

**Ceph.** In the [four-host deployment](../../../deployment/foundation/proxmox/README.md#ceph-deployment-by-host),
each Proxmox host runs one monitor (MON) and two object storage daemons (OSDs).
Only `pve01` and `pve02` run managers. Either can be active while the other stands by.
Losing both managers [impairs management](https://docs.ceph.com/en/squid/rados/operations/health-checks/#mgr-down)
but does not by itself establish an I/O outage. Check [MON quorum](https://docs.ceph.com/en/squid/rados/operations/add-or-rm-mons/)
independently. Three of the four monitors must be available.

Check [replica placement on physical media](../../../deployment/foundation/storage/README.md#step-1-record-live-storage-and-select-backup-interfaces)
for each [storage service](../06-data/README.md#reference-realization). With three
copies on distinct hosts and `min_size = 2`, losing two of those hosts leaves one
copy. Refuse that two-loss guarantee, including a drain plus a failure, even if
many more hosts run OSDs. Only hosts carrying a copy
of the affected data count toward this check. [7]

## Two scheduling layers

| Layer | Placement unit | Constraint belongs here |
| --- | --- | --- |
| Hypervisor | VM on physical host | Host eligibility and separation of guest replicas or Kubernetes control-plane VMs |
| Kubernetes | Pod on Kubernetes node | Pod anti-affinity/topology spread, requests, storage attachment and disruption policy |

Different Kubernetes node names do not prove different physical hosts. Pod spread by
`kubernetes.io/hostname` separates pods across node VMs; it does not tell Kubernetes whether those
VMs share a Proxmox host. Preserve physical separation at the hypervisor layer too. [4]

A hard rule separating three VMs across three hosts prevents co-location after host loss.
The two survivors may retain application quorum while the third VM waits for an eligible host.
To recover all three while preserving that rule, the design needs another eligible host and
capacity. Relaxing the rule changes the failure model; it must be a deliberate decision. [2][3]

## Choose protection for the service

| Need | Selected mechanisms | Remaining failure to test |
| --- | --- | --- |
| Planned hardware work with HA | [One-host maintenance](#planned-host-maintenance) with at least four eligible hosts | Quorum, placement and capacity during the drain and a subsequent loss |
| Automatic return after a host dies | VM HA plus safe disk access and N+1 capacity | Fencing, no-quorum and blocked-placement cases |
| Shorter interruption for client requests | Independent application members and routing/client failover | Process/member loss and client retries |
| Continued writes after member loss | Native database/consensus replication | Majority, lag, data integrity and shared storage loss |
| Recovery after deletion or storage/site loss | Independent retained backups and recovery access | Restore into a clean target with original keys/configuration |

The [identity view](../09-identity/README.md), [cache contract](../07-software-intake/README.md) and
[observability design](../11-operations/03-observability.md) select different combinations.
Measure outage and data loss against the service's recovery time and recovery point objectives
(RTO/RPO); do not infer them from a host count or a green HA status.

## Deployment and operation

- **Install:** [Foundation cluster/HA option](../../../deployment/foundation/proxmox/step-1b-cluster-ha.md).
- **Configure and maintain:** [Proxmox HA operations](../../../operations/01-hosting/proxmox-ha.md).
- **Look up a UI field:** [HA controls reference](../../proxmox-ha.md).
- **Size or expand:** [host budgets](01-runtime.md#scaling-and-host-capacity) and
  [Kubernetes capacity tasks](../../../operations/01-hosting/kubernetes-and-labs.md#add-capacity).
- **Recover data:** [backup/recovery design](../11-operations/04-backup-recovery.md).

## References

1. [Proxmox: VM migration](https://github.com/proxmox/pve-docs/blob/master/qm.adoc#qm_migration).
2. [Proxmox: HA, fencing and affinity rules](https://github.com/proxmox/pve-docs/blob/master/ha-manager.adoc).
3. [etcd: quorum and failure tolerance](https://etcd.io/docs/v3.6/faq/#what-is-failure-tolerance).
4. [Kubernetes: pod topology spread](https://kubernetes.io/docs/concepts/scheduling-eviction/topology-spread-constraints/).
5. [Microsoft: active-active and active-passive failover cluster models](https://learn.microsoft.com/en-us/windows-server/failover-clustering/failover-clustering-overview).
6. [Proxmox VE Cluster Manager, Quorum and Corosync External Vote Support](https://github.com/proxmox/pve-docs/blob/master/pvecm.adoc).
7. [Ceph pool configuration, number of object replicas and minimum replicas for I/O](https://docs.ceph.com/en/squid/rados/operations/pools/#setting-the-number-of-rados-object-replicas).
