# Select host topology and check combined workload capacity

Use this check when multiple Terraform roots share the same physical capacity. Start with the
[decision view](../reference/capabilities/04-hosting/05-availability.md#check-the-whole-workload)
and [size the surviving hardware](../reference/capabilities/04-hosting/05-availability.md#size-the-surviving-hardware).
Let `F` be the SLA's `requiredHostLosses`. Check each combination of one through `F`
unexpected host losses. A planned drain consumes a separate host.

| Selection | Healthy population | Cases that must fit |
| --- | --- | --- |
| `ha` | At least three distinct, eligible hosts | Healthy placement and all loss combinations |
| `maintenance` | At least four distinct, eligible hosts | All HA cases, every drain and every further loss combination from the same evacuation per drain |

At `F = 1` five maintenance hosts give five losses, five drains and twenty interrupted drains.
The four-host minimum applies once. An unplanned loss during maintenance stops the rollout.
[Restore and requalify](../operations/01-hosting/proxmox-ha.md#interrupted-host-maintenance)
before continuing. Time service, first host return and full protection separately.
Inspect the [outage report](#read-the-outage-report) to see which placements, voting
domains or storage pools limit the selection. [Compare maintenance topologies](#compare-maintenance-topologies)
before committing to a host count or replica policy.

1. [Choose a topology](#choose-a-topology-once) and decide whether to [capture the physical inventory](#capture-the-physical-inventory).
2. [Record the pool](#record-the-complete-pool) and [join the plans](#join-the-terraform-plans).
3. [Bind the observations](#bind-the-observations) if selected. Then [check the design](#check-a-private-design) or [review the current plan](#review-the-current-plan).
4. After an authorized change, [verify the resulting placement](#verify-the-resulting-placement).

## Choose a topology once

1. From the upstream checkout, start with the private [host selection](protected-capacity.md#select-the-service-and-restoration-plan).
   Use `setup` of `hosts`, `claim` of `ha`, the environment, current `modelSourcesSHA256`,
   the approved host-loss restoration plan and the complete `hosts` array. Each host maps
   one `nodeName` to an independent `physicalHostId`. Add one field such as
   `"topology": {"profile": "maintenance", "hostCount": 5}`. Under `restorationPlan.sla`
   set `requiredHostLosses` to an integer of at least one and `firstHostDeadlineSeconds`
   to a positive integer no greater than `protectionDeadlineSeconds`. Keep site identities outside Git.
2. With the [pinned Linux tools](publication.md), evaluate the requested count and the count
   derived from distinct identities. Set `private` to a protected working directory.

   ```bash
   python3 scripts/skyview/check_topology.py \
     --selection "$private/request.json" --output "$private/hosts.json"
   ```

3. Review the resulting host mapping and retain its native assessment with the approved revision.
   [DeploymentTopology](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml)
   binds server and runtime populations to one configuration. The evaluator runs
   `TopologyAllowed` on this selection. The generated Shared `scripts/capacity-model.json`
   carries the published floors, legacy baseline count, model digest, baseline loss budget
   and [Ceph datastore selection](#qualify-ceph-backing).
   The private `topology.native` result binds the environment, model, profile, count and sorted host
   map. A digest detects accidental drift. Protect approval records and their provenance separately.
   Re-evaluate the original request after a change. Never edit a successful receipt.
4. Use this same approved selection as the base of each enrolled root's private `pool.json`.
   For an existing protected guest selection copy the approved `hosts` and `topology` into
   `selection.json`, retaining its own guest request, members, claim and restoration plan.
   Explicit topology in a guest selection requires a pool. An existing host selection without
   topology still selects exactly three hosts. Existing unenrolled roots retain their individual
   checks and cannot establish a combined capacity result.

Changing the count leaves Terraform resource keys, host preparation, private inventory, guest
parameters and storage configuration under their existing owners. Update them deliberately.
No host creation, voter change, VM migration or automatic rewriting of site inputs follows from
adding a model occurrence. A cluster with its own [selected KaaS bindings](implementation-binding.md#verify-the-selected-control-kaas-topology)
still needs to meet those bindings. The combined check cannot waive a stricter consumer requirement.

## Capture the physical inventory

Use this optional path to compare an approved hardware list with current measurements before
planning and again after deployment. Pools without `hardware` and `inventoryEvidence` continue
to use owner-supplied records. Once you select discovery, supply both fields. A failed
comparison calls for investigation and fresh evidence.
For the selected ZFS and Ceph design, use the [storage collection options](#qualify-observed-storage)
on the first collection and on every subsequent one. Basic inventory alone checks membership
and raw disk limits. It leaves the actual extent mappings and free space open.

Use the same reviewed revision of [Shared](../../shared/scripts/check_inventory.py) throughout.
Set `shared` to the upstream `shared/` or generated `<prefix>-shared/` directory on each machine.
The host commands need only its reviewed scripts. Leave private configuration and deployment
credentials on the workstation. Keep samples, including UUIDs, serial numbers and MAC addresses,
in protected storage outside Git. Check the clocks on every host and the workstation. Create
a new directory for each collection. On each host set `samples` to that local directory.
Use a new private file for every `--output` and preserve previous records with their change.

### Collect on the hosts

Run on **each physical Proxmox node** with Python 3, `lscpu`, `lsblk` and read access to
`/proc/meminfo`, the system UUID in `/sys/class/dmi/id/product_uuid` and device details in
`/sys`. Use the node's short name for the file, shown here for `pve01`.

```bash
python3 "$shared/scripts/check_inventory.py" host --output "$samples/pve01.json"
```

Check the file's `observedAt` and `host.nodeName` before transferring it. Only whole local
disks with usable identifiers and physical Ethernet ports contribute to this inventory.

For **one integrated Ceph datastore**, also run this once on a cluster node with read access
through `pvesh` and `ceph`. Use the planned Proxmox ID, shown here for `vm-data`.

```bash
python3 "$shared/scripts/check_inventory.py" cluster --datastore-id vm-data \
  --output "$samples/cluster.json"
```

Check `observedAt` and the `cluster` record. Confirm `cluster.fsid` against the approved Ceph
cluster and record it as `storage["vm-data"].clusterFsid` in the private pool source.
This keeps a second cluster with the same node and pool names from passing the comparison.
Confirm the observed RBD pool name and replica
settings, online cluster membership, MON quorum, active and standby manager hosts, and
each OSD's CRUSH host. This path requires every OSD to be up and in, all approved nodes
online, and one replicated RBD datastore configured for every node. Use an explicit pool.
The hostnames in MON and manager metadata must match the exact short Proxmox node names.
Verify actual datastore access from each node separately.
External monitor addresses or a separate data pool fall outside its scope. Omit the cluster capture
and `--cluster` below for a pool without Ceph.

### Qualify observed storage

Use these commands **in place of** the two basic captures above. On every Proxmox node,
check both VM disk stores. Include `--ceph-media` on each OSD host, all four in the product
selection. Run the second command once from one cluster member.

```bash
python3 "$shared/scripts/check_inventory.py" host \
  --local-id local-zfs --shared-id vm-data --ceph-media --output "$samples/pve01.json"
python3 "$shared/scripts/check_inventory.py" cluster --datastore-id vm-data \
  --placement --output "$samples/cluster.json"
```

Keep the Proxmox ID separate from the RBD pool name. The collector reads the pool from the
registration. The `cephfs` and fallback `local` Import stores are outside this VM disk check.
Use read access to the following sources. The collectors never activate a store or run a write test.

| What the sample establishes | Supported selection and limits |
| --- | --- |
| [VM storage registrations](../../shared/scripts/pve_storage.py) | One enabled local ZFS dataset and one integrated RBD store with image content on all nodes. Check the [cached Proxmox availability report](https://github.com/proxmox/pve-manager/blob/master/PVE/API2Tools.pm) against live backend capacity. Use `zfs list` and [OpenZFS status JSON](https://openzfs.github.io/openzfs-docs/man/master/8/zpool-status.8.html) with integer counters. Healthy disk, mirror and RAIDZ data devices are supported. Auxiliary device classes need separate review. |
| [Host media](../../shared/scripts/osd_media.py) | Read activated [BlueStore](https://docs.ceph.com/en/squid/rados/configuration/bluestore-config-ref/) directories under `/var/lib/ceph/osd/ceph-N`. Trace block, optional DB and WAL links through `lsblk` to one physical disk per extent. A partition, LVM or encryption layer can intervene. Keep local disks separate. Charge each data medium once and sum all extents sharing a disk. |
| [Replica placement](../../shared/scripts/ceph_placement.py) | Check a stable, healthy Squid cluster, one quota-free replicated pool and the ordinary root → host → OSD rule across the full population. Compare both the intended and acting OSD sets of every [placement group](https://docs.ceph.com/en/squid/rados/operations/pg-states/). Require identical sets in the same order, distinct hosts, full replica count and `active+clean`. Class-specific subtrees, custom weight sets and other rules need independent review. |

Preserve the complete samples with the approved revision. The normalized records retain
identities and measured budgets. They cannot authenticate the collector, prove an atomic
cluster snapshot, establish client write permission or guarantee VM I/O during a failure.
Investigate a rejected capture before collecting another sample.

### Review the hardware baseline

Transfer one file per node and any cluster file securely to the **review workstation**.
Set `samples` there to the directory containing this collection, for example
`$private/before`. In Bash, list every node in `hosts.json` once. The example uses four.

```bash
hosts=(--host "$samples/pve01.json" --host "$samples/pve02.json"
       --host "$samples/pve03.json" --host "$samples/pve04.json")
storage=()
# Uncomment only for observed storage qualification.
# storage=(--cluster "$samples/cluster.json")
python3 "$shared/scripts/check_inventory.py" draft \
  --selection "$private/hosts.json" "${hosts[@]}" "${storage[@]}" --output "$private/draft.json"
```

Check the draft against the independent asset register before merging it into the
[pool source](#record-the-complete-pool). For subsequent collections, compare against
that approved record. Review any replacement or change before accepting a new baseline.

| Draft field | What to verify |
| --- | --- |
| `hardware[physicalHostId].systemId` | Match the lowercase firmware UUID to the approved physical asset and the node running on it. |
| `disks` and `nics` on that asset | Check each whole disk's `id` (`wwn:` or `serial:` prefix) and `bytes`, and each physical Ethernet port's `name` and `mac`. Check the actual cabling and network paths separately. |
| `localMediaIds` on that asset | For nonzero `capacity.localGiB`, list the disk IDs backing local storage. Enter the qualified usable GiB after accounting for the storage layout. Keep these disks separate from Ceph media. |
| `limits[nodeName]` | Verify `physicalHostId`. Match `capacity.physicalCores` to the online socket/core pairs, counting SMT siblings once. Limit `capacity.memoryMiB` to the kernel's `MemTotal` rounded down to MiB. |
| `storageQualification` | With the storage options, review `localDatasets` by node, `poolId`, `ruleId`, `ruleName`, `pgCount` and `osds` by OSD ID. Each OSD pins its UUID and any separate `dbMediaId` and `walMediaId`. Keep the data disk ID in the existing [Ceph selection](#qualify-ceph-backing). |

Merge the reviewed `storageQualification` field into the private pool **before exporting
any plans**. Its presence requires complete storage samples through binding, review, readback
and renewal. Review changes such as PG autoscaling and OSD replacement against the baseline.
Free bytes can change between collections. The sampler never approves new devices or reserves.

## Record the complete pool

Keep `pool.json` in the owning tier under `.terraform/protection/<setup>/<environment>/`.
Talos uses `kubernetes/prod`. The table lists **additional** fields on the approved hosts document.
Use a single protected change window covering all roots. Acquire the site's exclusive change
authority before review and retain it through readback. The scripts do not lock other repositories.
If another writer changes demand, restart review with a fresh inventory and peer exports.

Set `directory` to the owning tier's protection directory. For discovery, prepare
`$directory/pool-source.json` from the approved selection and reviewed draft. Complete
the fields below and [bind the observations](#bind-the-observations) to produce `pool.json`.
The collector cannot establish inventory completeness, exclusive access or path qualification.

| Field | Source and check |
| --- | --- |
| `observedAt`, `maxAgeSeconds` | Time with timezone and approved positive age limit for inventory and every plan. Future or stale inputs block review. |
| `inventoryComplete`, `exclusiveChange` | Set both true only after reconciling all residents, reserved demand and in-flight work, and excluding concurrent changes across the pool. Owner declarations require independent evidence. |
| `limits` | Key by actual node name. Supply observed `physicalHostId`, `online`, `pathsVerified`, `networks`, `storage`, `capacity` and `reserved`. Every host must be qualified. Networks are SDN VNet names or bridge names with an optional `:VLAN` suffix. |
| `capacity`, `reserved` per host | Use integral `physicalCores`, `memoryMiB` and `localGiB` in both. Record the approved usable capacity and reserve platform overhead, metadata, temporary copies and other committed margins once. |
| `sizing` | Record the minimum surviving population, growth, peak CPU assumptions and CPU ceilings [below](#size-each-host). |
| `voting` | Include `cluster` and each other host voting domain. Each has distinct `nodes`, a fixed `quorum` and Boolean `externalVote`. Credit one external vote only with `externalVoteQualified` true and independent evidence of availability in every case. |
| `storage` | Key by actual datastore ID, including auxiliary storage. Require `qualified` for every backing. Record independent accessibility, I/O, recovery and worst-case usable capacity with the provider. See below. |
| `cephManagers` | For each Ceph `monitorDomain`, supply one [set of manager hosts](#qualify-ceph-backing) shared by all stores in that domain. Omit the field for a pool without Ceph. |
| `workloads` | Key by string VMID across all roots. For each, provide `root` such as `tier-0/kubernetes`, exact Terraform `address`, `eligibleHosts`, `canEvacuate` and `canRestart`. Restrict eligibility for devices, permitted paths, affinity and recovery dependencies. |
| `groups` | Map each additional protection group to distinct string `members`, positive `minimumSurvivors`, `voters` and `quorum`. Use `[]` and `0` for nonvoting groups. Use `{}` when none are required. The checker adds groups for selected redundant guests and Talos voters from the plans. |
| `peerPlans` | Key each other root by `tier-N/setup`. Each entry has a sibling JSON `file` and the approved file's lowercase `sha256`. For deployment, Terraform provides the current root directly. For a private design check, include every root. |

For generic shared and external storage, set `kind` to `shared` or `external`. Supply `capacityGiB`
and `reservedGiB` on each independently budgeted datastore. Account for aliased backing capacity
only once by allocating disjoint budgets. Shared storage also requires the distinct
`replicaHosts` protecting this data and a positive `minimumOnline`. Use a demonstrated worst-case
replica placement, never a count of disks. For `local` storage, the host budget applies to one
local datastore per destination. Require `recoveryVerified` for a proven independent recovery
path. A matching datastore name on a second host cannot establish recovery. Reserve EFI, TPM,
initialization, installation media and any recovery copies outside the summed VM data disks.

In each voting domain remove up to `F` voting hosts plus one for maintenance. Keep the configured
denominator fixed. Four ordinary votes require three, so maintenance plus one loss leaves too few.
Even with independent voting support, three separated VM voters cannot restart separately on two hosts.

### Size each host

Use integers in `sizing`. After the selected losses and any drain, at least `minimumOnlineHosts`
(two or more) must remain. Subtract each host's reserves, then allow `growthPercent` (zero or more)
once on demand. Divide net memory and local space by `1 + growthPercent / 100` and round down.
Memory cannot be overcommitted.

For CPU, use the smaller of `cpuRatioCapPercent / 100` and `cpuTargetPercent / cpuPeakPercent`
as the vCPU allowance per net physical core. Apply the same growth divisor and round down per host.
The ratio cap is at least 100. Target and peak range from 1 to 100. An omitted peak means 100.
A peak below 100 requires `cpuEvidence` identifying the measured workload and revision.
For example a 200% cap and 80% target allow 2 vCPU per core at a demonstrated 40% peak,
or 0.8 vCPU per core with no peak evidence, before growth.
These are local planning limits. Validate the assumed peak under representative concurrent
load as described in [Red Hat's KVM CPU guidance](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/6/html/virtualization_administration_guide/form-virtualization-overcommitting_with_kvm-overcommitting_virtualized_cpus).

### Qualify Ceph backing

Use the [per-host Ceph deployment](../deployment/foundation/proxmox/README.md#ceph-deployment-by-host)
and the [storage fixture](../../tests/test_ceph_capacity.py) to reconcile each replicated store.

Key `storage` by the Proxmox datastore ID in the plan.
For the [default VM boot path](../reference/platform-inputs.md#vm-disk-storage),
use `storage["vm-data"]` with `kind: "ceph"` and the independently verified RBD
`poolName`. Read the [datastore configuration](../deployment/foundation/storage/README.md#choose-the-native-interface)
before completing these fields. Leave qualification open if the backend or pool is unknown.
The generic `kind: "shared"` uses a different capacity check and cannot qualify Ceph.
Qualify any alternate site ID against its own backing. Charge an explicitly local disk
to `local-zfs` even if the same VM boots from Ceph. Account for template imports on
`cephfs` separately, reserving their space when they share the same OSDs.

| Field under `storage[datastore]` | Required evidence |
| --- | --- |
| `poolName` | Read the RBD pool name from the Proxmox datastore configuration and confirm it against the commissioned Ceph cluster. |
| `kind: "ceph"`, `qualified: true`, `failureDomain: "host"` | Verify the actual host failure domains. Record replica `size`, `minSize` of at least two and Boolean `requireRebuildWhileDown`. |
| `monitorDomain` | Name the independent MON voter group under `voting` with `externalVote: false`. Check quorum throughout the loss budget. |
| `osds` | List each device's `id`, `host`, `mediaId`, `rawGiB` and `reservedGiB`. Count each OSD and physical medium only once across stores. With discovery, use IDs such as `osd.0` for all OSDs and match each `mediaId` to the disk ID on that host. Verify the OSD-to-device mapping independently. |
| `fabric` | Key by every MON, manager, OSD and client host. Require `hostFabric: true`, `qualified: true` and the same distinct `publicVlan` and `clusterVlan` on the host storage network outside guest SDN. |

For `monitorDomain` named `ceph`, the four-host example uses this field at the top level of `pool.json`.

```json
{"cephManagers": {"ceph": ["pve01", "pve02"]}}
```

Each domain needs distinct approved hosts with qualified Fabric paths for each
store it serves. The order has no meaning. Reject missing or additional domains.
The pair above covers one absence. It fails the interrupted maintenance requirement.
For a drain and another failure, a candidate needs at least three eligible manager
hosts, for example `["pve01", "pve02", "pve03"]`. The placement check removes the
same hosts as the workload check. Loss of the last manager blocks admission.
In `sizing.ceph[datastore]`, check `poolName` against the commissioned pool and compare
`managerHosts` and `managerCount` with the selected set.
`survivingManagers` reports the worst-case number left after the approved absences.
`managerCoverageRetained` means at least one selected host remains. Check the
[active and standby daemons](https://docs.ceph.com/en/squid/mgr/administrator/) separately.
One approved host must run the available active daemon and every other selected host
must run a ready standby. Capture a fresh sample if the manager map changes during
collection. A surviving standby may need promotion. Prove uninterrupted management
with [interval evidence](protected-capacity.md#ceph-management-and-first-return).

The [Ceph check](../../shared/scripts/ceph_capacity.py) rounds logical demand up after growth
and deducts `headroomPercent` from each host's space after device reserves. The Homelab planning
allowance defaults to 20%. Check one copy per host, then remove the largest host budgets.
Check the site's [Ceph fullness and backfill limits](https://docs.ceph.com/en/squid/rados/operations/health-checks/)
separately. A global free-space percentage cannot guarantee that a specific OSD can backfill.
Each unavailable host can take one copy of the same data. With three copies and `minSize: 2`,
two absences fail regardless of OSD host count. Choose the rebuild milestone explicitly.

- Use `requireRebuildWhileDown: false` for the Homelab requirement. At the first safe
  host return within the SLA, the remaining storage hosts must have capacity to restore
  every copy. Keep the maintenance target excluded. Check every possible first return
  in `firstReturns` and leave any other failed members out.
- Use `true` for a stricter site that needs the same space before any host returns.

`canRebuildWhileDown` describes space during the original outage. In the aggregate
report, `rebuildAbsentHosts` and `rebuildCapacityGiB` use the required milestone.
Both choices require immediate quorum, continuous management and the I/O floor.
Verify actual placement groups, client I/O and recovery time separately.

### Read the storage budgets

For observed storage, inspect `sizing.inventory.storage` alongside `sizing.ceph`. The latter
checks all VM disk commitments, growth and the selected failure budget. The former compares
**additional** demand with measured free space. A pass requires both checks.

1. For each VM, the [plan reader](../../shared/scripts/workload_plan.py) retains
   `sizing.storageAction`. Charge the full final size of creates and, conservatively, updates.
   No-ops consume no new space. Charge growth on all final VM disks, rounding up separately
   for each local host and the shared store. After matching the deployed guests, only growth
   remains pending. Budget other writers, snapshots, auxiliary volumes and thin provisioning
   exposure separately in the approved reserves.
2. Read `budgets["local/<node>"]` after the local reserve. For `budgets.shared` take the lowest
   of the per-node reports, the [pool availability estimate](https://docs.ceph.com/en/squid/rados/operations/monitoring/)
   and what the distinct hosts can hold at the selected replica count. Cap each OSD at its
   approved raw GiB, subtract its reserve and retain the configured percentage of its full
   observed size. A single OSD below the watermark blocks the comparison.
3. Use `rebuildAbsentHosts` at the chosen milestone. Discard that many of the largest
   host free budgets. Separately sum the largest host occupancies, including other pools,
   as `lostRawGiB`. Always require enough remaining domains and a `budgets.rebuild`
   raw-space budget for these lost bytes plus every copy of the pending demand.
   For example, four hosts with two OSDs each, 500 GiB net free and 200 GiB occupied per OSD
   leave 3,000 GiB free after one loss. Replacing 400 GiB and adding three copies of 160 GiB
   takes 880 GiB. This arithmetic cannot establish where CRUSH will backfill individual PGs.

Each budget requires `availableGiB >= additionalGiB + recoveryGiB`. The
[private native check](#check-a-private-design) evaluates those inputs with `StorageHeadroom`.
The post-change proof reports fresh budgets under `storage`. Missing storage results leave
observed qualification open. Check actual client paths, recovery time and durability separately.

## Join the Terraform plans

Use the current generated Shared scripts and the same approved topology for all roots.
Export each peer's full, refreshed, reviewed binary plan from its owning Terraform context.
Use the appropriate root, environment and private paths. For a protected guest root also
pass `--selection "$directory/selection.json"`. Keep binary plans private.

```bash
set -o pipefail
terraform show -json "$plan" |
  python3 "$shared/scripts/check_workload.py" export \
    --root tier-0/kubernetes --environment prod --plan-file "$plan" \
    --pool "$private/hosts.json" --output "$directory/control.json"
sha256sum "$directory/control.json"
```

The [plan projection](../../shared/scripts/workload_plan.py) counts every deployed VM in the
final plan, including unchanged guests. Keep template builds outside workload plans and reserve
their storage separately. A template in place of a guest blocks review.
Each guest's `sizing` records the [catalog](../../shared/config/guest-sizes.json)
key `size`, its `source`, explicit `overrides`, `sockets`, `bootGiB` and `dataGiB` by interface.
Use the actual catalog keys such as `small` and `medium`. A directly sized Talos node can supply
both CPU and memory without a catalog match. Its size is null and its source is `explicit`.

Check effective cores times sockets, dedicated memory, boot and data disks by datastore,
auxiliary stores, NIC attachment and voter roles. An override changes the totals even if the
size key stays the same. Incomplete, unknown or conflicting values, destructive changes and
unsupported resources such as mixed container inventories block approval. Withhold approval
if any resident or recovery path cannot be reconciled.

### Bind the observations

For discovery, pin the approved `peerPlans` in `pool-source.json` first. Include all roots
for design review or only the other roots for deployment. On the review workstation use
the `hosts` array and `samples` directory from the [collection](#review-the-hardware-baseline).

```bash
python3 "$shared/scripts/check_inventory.py" bind \
  --pool "$directory/pool-source.json" "${hosts[@]}" --cluster "$samples/cluster.json" \
  --output "$directory/pool.json"
```

Check the output for `inventoryEvidence` with the approved `topologySHA256`, host samples
and, when applicable, the cluster sample. Each capture records its start in UTC as
`observedAt`. Every sample must be within `maxAgeSeconds` and no later than the current
time at binding and subsequent checks. Binding preserves the source timestamps and flags.
Allow enough time for the plan, deployment and readback within the approved window.
The readback rechecks the original samples as well as the new ones. If the original
evidence expires, withhold qualification and start a fresh review. Preserve the old records.

For **design diagnosis only**, if the required rebuild cannot fit during the selected outage,
add `--design` to the pre-change `bind` command and use a private `design.json` as output.
This keeps the failing rebuild budget available for inspection. It cannot be used with
`--observation`. Planning and readback recompute and enforce the original limits.

### Check a private design

For an offline design review, copy the complete pool into a protected working directory as
`design.json`. Pin **all** exported reviews in `peerPlans`, including the current root.
Keep the exports beside the file. From upstream with the [pinned evaluator](verification.md),
use private paths for both files.

```bash
python3 scripts/skyview/check_sizing.py --pool design.json --output sizing.json
```

Review `status`, `modelSourcesSHA256` and `poolSHA256` against the approved inputs.
Within `sizing` compare `bySize` with the inventory and `demand` with each VM's effective
settings. Read `vcpu`, `memoryMiB` and `diskGiB` as totals. `bootGiB` and `dataGiB` split
the same logical disk total. `localGiB` is its host-local share. Inspect `ceph` separately.
For discovery, check `sizing.inventory.status` for `matched` and `observedFrom` for the
oldest sample time. Review the host comparisons and confirm `cephDatastore` identifies
the selected store or is null for a pool without Ceph.

`minimumNet` is the aggregate floor. For equal hosts `minimumNetPerHost` covers both the
rounded average across `survivingHosts` and the largest individual VM in each dimension.
`minimumInstalledPerHost` adds the largest reserve. `worstSurvivingNet` excludes the largest
unavailable budgets per dimension. Inspect `native` and the placement `assessment` when
present. A floor alone cannot prove placement. This check grants no deployment approval
or runtime qualification.

### Compare maintenance topologies

**Keep the four-host product selection on hold for maintenance with a further failure.**
Four remains the population minimum. More hosts alone cannot guarantee two live copies
from three when the drain and the failure can take two different copies offline.
The [selected configuration](../../architecture/model/configurations/FourHostMaintenance.sysml)
stays unchanged. The alternatives below are design checks only.

The [worked comparison](../../tests/test_protected_topology.py) holds three protected pairs
on the same first three hosts. Six medium VMs request 12 vCPUs, 24 GiB of RAM and 780 GiB
on `vm-data`. Growth of 10% brings disk demand to **858 GiB**. Each host has 18 cores
and 34 GiB of RAM, with two cores and 2 GiB reserved. Each contributes two 1,000 GiB
OSDs with 100 GiB reserved per disk and 20% headroom after reserves, leaving 1,440 GiB.
All hosts vote in the cluster and MON domains. Test the original manager pair
and a separate placement with one manager on each of the first three hosts.

**Five hosts, four copies and three manager hosts** form the smallest passing
candidate for this workload. Keep one manager available, two copies for I/O and
quorum in each voting domain from the moment of failure. Restore the failed host
within the SLA. Verify capacity for all four copies then, while the maintenance host
stays out. The example uses service, first host and protection targets of 30, 180 and
300 seconds. These are synthetic inputs. Continuous management needs separate evidence.

| Hosts | Votes left / needed | Storage hosts at first return | Cases | Refused with 3 copies | Refused with 4 copies |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 4 | 2 / 3 | 3 | 21 | 12 | 12 |
| 5 | 3 / 3 | 4 | 31 | 20 | **0** |
| 6 | 4 / 4 | 5 | 43 | 30 | **0** |

These counts use three managers and include healthy placement, ordinary failures,
drains and every ordered drain followed by one failure. All six VMs fit throughout.
For example, drain `pve01` and lose `pve02` in the five-host candidate. The three
remaining hosts retain three votes and at least two copies. Only `pve03` remains
eligible for management. When `pve02` returns the four available hosts can each hold
858 GiB. If only 857 GiB fits on one of those four, that return fails.

For `A = 1 + F` simultaneous absences, this design needs at least `A + 1` independent
manager hosts and `minSize + A` host-separated copies. With one returning storage
host the rebuild floor is `copies + A - 1` storage hosts. If the first host to return
has no OSDs it contributes no storage domain. Check each assignment directly.
The [Ceph pool documentation](https://docs.ceph.com/en/squid/rados/operations/pools/)
explains the I/O floor.

Two variations show what drives the minimum.

- With only the original two managers, draining either and losing the other removes
  management. Both cases block even on six hosts with four copies. Check `managerGaps`.
- With three managers and the stricter rebuild while down, the four-copy floor rises
  to six storage hosts. Four, five and six hosts then refuse 20, 20 and zero cases.
  Sufficient space never proves uninterrupted takeover, actual backfill or a met SLA.

#### Compare private inputs

Prepare a separate [reviewed design](#check-a-private-design) for each candidate,
including its own physical mapping, approved topology, complete plan exports and any
required observations. Keep the same environment, workloads, starting placement,
protection groups, quorum policy, growth, SLA and storage obligations. Expand the
host set without replacing existing hardware. A membership list covering the entire
pool may grow with it. A fixed subset must stay fixed. Keep manager assignments and
the storage pool identity unchanged. Never reuse an earlier topology's receipts.

From the checkout, add one `--compare-with` per additional private input. This
example compares the same four-copy policy on three host populations. Check
`managerHosts` and `rebuildAt` before using the results. Compare a different manager
placement or rebuild milestone in a separate run.

```bash
python3 scripts/skyview/check_sizing.py --pool "$private/four/design.json" \
  --compare-with "$private/five/design.json" --compare-with "$private/six/design.json" \
  --output "$private/comparison.json"
```

Match `candidates` to `designs` by `poolSHA256`. Each retains its own topology,
native results and outage report. `smallestPassingHostsByCopies` groups the smallest
**tested** passing population by copy count for the selected VM datastore. A null
value means none passed for that policy. An incomplete comparison withholds all
minima. The command succeeds only with complete coverage and at least one passing
candidate. Other candidates may still be blocked. Inspect each refusal and management
gap. Evidence must remain fresh through the last evaluation. Repeat after any change
to the workload, protection requirements, host budgets or provider selection.

### Read the outage report

Read `assessment` in the private sizing result. The command exits unsuccessfully for
a blocked design. When the inputs can be reconciled, the report preserves the reasons
and individual cases. If even the intact providers cannot be validated, resolve
`initialFailure` first. Missing or invalid inputs can prevent a report altogether.

| Question | Where to look |
| --- | --- |
| Did the full selection pass? | Check overall `status`, `aggregateFailure` if present and `coverage`. The latter includes the healthy case. Never accept incomplete coverage, an exhausted search or a failed worst-case bound. |
| Which workloads survive a failure? | Compare `healthy` with `losses[pve02]`. For a larger SLA budget also inspect `multipleLosses`. Each group's survivors and votes precede restart. `restartTargets` and `remaining` describe one simultaneous assignment and its aggregate spare capacity. |
| Can we take one host out? | In `drains[pve04]`, inspect `drainStatus` for the move alone, then `status` for the entire window. All child loss cases use that one `evacuationTargets` mapping. A blocked window can show a candidate mapping for diagnosis. An impossible evacuation has no child placements. |
| What stops recovery? | Read `blockers`, `workloadStatus`, `voting` and `storage` together for the same missing hosts. A restart assignment cannot compensate for absent votes or an unsafe disk. Follow [storage budgets](#read-the-storage-budgets) for the aggregate check. |
| What must return? | The loss case's `recovery.failedHosts` excludes the planned `maintenanceTarget`. Restore failed members first. `requalifyHosts` is the population needed for the same window. Require the complete original membership before another drain. |

For example, read `assessment.drains.pve04.losses.pve02` with `pve04` still excluded.
Four equal voters require three votes and only two remain. Three host-separated copies
can fall to one, below the two-copy I/O floor. The [four-host example](../../tests/test_outage_analysis.py)
passes the four individual losses and the four moves alone. All twelve interrupted
cases fail. A fifth voting host fixes that vote count. Three copies still cannot
guarantee two after two independent absences. Evaluate the selected replica policy
and rebuild requirement separately from the population floor.

The [analysis](../../shared/scripts/outage_analysis.py) removes the same hosts from each
voting and storage domain. It preserves the configured voting denominator and credits
qualified external votes only in the domains that own them. When measured storage is
selected, incoming local disks must also fit the free space left after pending work
and growth. The Ceph report projects the sampled acting sets without assuming repairs
between losses. Compare `belowMinSizePGs` and `minimumObservedCopies` with the guaranteed
`survivingCopies` across legal placements. A favorable snapshot cannot increase this
guarantee. Inspect manager coverage independently of MON votes and replica counts.

`assessment.restoration` identifies the approved owner, procedure, SLA revision, clock
origin and three targets. A projection leaves the verdict `not-assessed`. For an actual
failure use the [incident evidence procedure](protected-capacity.md) to record service,
first host return and full protection from the same start event. A planned move starts
no incident clock. A report never authorizes a drain, a restart or a return to service.

### Review the current plan

For deployment, list only the other roots under `peerPlans` in `pool.json`. Use `{}` for
a single root. Put the reviewed peer projections beside the file and pin their digests.
Use the tier's normal [guest](../../shared/scripts/deploy.sh) or
[Kubernetes](../../shared/scripts/kubernetes-cluster.sh) plan path. Both call the
[combined check](../../shared/scripts/check_workload.py) on the current binary plan.
It checks exact membership across all projections and saves `<plan>.pool.json` privately.
Review the binary, net budgets, baseline placement, `losses`, applicable `multipleLosses`,
`drains`, `evacuationTargets` and `restartTargets` before an authorized change.
Regenerate pre-upgrade Kubernetes plans with `bash scripts/kubernetes-cluster.sh plan`
to capture the required review context.

The [placement search](../../shared/scripts/workload_capacity.py) keeps unaffected guests
fixed and tries simultaneous placements for every displaced guest. It checks group survival
and quorum **before** restart and separation on each resulting assignment. A single evacuation
must work for every subsequent loss combination. An exhausted search is inconclusive and blocks apply.
The wrappers recheck the plan, peer hashes, current pool and decision before applying.
A successful provider apply retains the exact reviewed receipt as `applied.pool.json` beside
the pool. Keep it with the original plans, deployment revision, owner approvals and change record.

## Verify the resulting placement

Collect independent provider inventory after apply. In `observed.json` supply
`receiptSHA256` for the retained file, `appliedAt`, `observedAt`, `inventoryComplete`,
the newly observed `limits`, `storage` and `voting`, and the complete `guests` array.
For Ceph, read back each datastore's `kind` and `poolName` and report the observed
`cephManagers` mapping. A change of active manager within the approved set leaves
placement unchanged. A move outside that set requires a new review.
With physical inventory the collector records the available active host first and
the other selected hosts as standbys. Without physical inventory also supply
`cephManagement` by domain with `activeHost`, all other approved hosts in
`standbyHosts`, and verified `available: true` and `probePassed: true`.
This sample establishes current roles only. Retain the management interval separately.
Record `externalVotes` by domain with Boolean witness reachability. Only a reachable,
qualified witness counts in its own domain. Check the full outage budget on current voters.
For each guest report the same normalized fields as the workload projection except the
Terraform `address` and `sizing` provenance, plus `running`. Read actual VMID, name, node,
resources, networks, disks and applicable voter role from the providers. Do not copy planned values.

With discovery, prepare those fields in `observed-source.json`. [Collect again](#collect-on-the-hosts)
at or after `appliedAt` and later than the corresponding pre-change samples. For incident
recovery, take new samples after the incident begins. Set the observation's `observedAt`
when the observation is complete so that no sample postdates it. On the review workstation
set `samples` to the new directory, for example `$private/after`, and rebuild
the [Bash `hosts` array](#review-the-hardware-baseline) with those paths. Keep the approved
`pool.json` and original receipt unchanged. Retain the previous observation before
writing a new `observed.json`.

```bash
python3 "$shared/scripts/check_inventory.py" bind \
  --pool "$directory/pool.json" --observation "$directory/observed-source.json" \
  "${hosts[@]}" --cluster "$samples/cluster.json" --output "$directory/observed.json"
```

For both paths, compare the complete observation with the retained receipt on the review workstation.

```bash
python3 "$shared/scripts/check_workload.py" observe \
  --pool "$directory/pool.json" --receipt "$directory/applied.pool.json" \
  --observation "$directory/observed.json" --output "$directory/placement.json"
```

A match records only the supplied inventory comparison within the approved window.
With observed storage, inspect `outageCoverage` in the fresh proof. The checker repeats
placement and loss analysis with the new free space and PG map before accepting a match.
Keep `applied.pool.json` and the raw `observed.json` for
[renewing host protection](protected-capacity.md#check-a-current-observation).
Collect fresh evidence after a loss or repair. A new placement or provider budget needs
a new review. Verify live quorum, actual HA enrollment,
fencing, recovery media, traffic, application membership, service continuity and restoration
separately. Record the owner's intended-use decision under `HL-VAL-PLATFORM-TOPOLOGY`.

## Reproduce the repository checks

The [combined capacity fixture](../../tests/fixtures/CombinedCapacityProbe.sysml) and
[hardware sizing fixture](../../tests/fixtures/HardwareSizingProbe.sysml) exercise native
predicates independently of a private selection.
The [pool fixture](../../tests/test_workload_pool.py) supplies a synthetic five-host example
with a VM pair, three voters and a worker. It also checks a three-host HA selection, a four-host
voting refusal, insufficient storage and roots that fit separately but exceed a shared budget.
[Host](../../tests/test_host_inventory.py) and [cluster](../../tests/test_cluster_inventory.py)
fixtures simulate provider responses. The [inventory check](../../tests/test_check_inventory.py)
compares synthetic observations with approved hardware.
The [storage tests](../../tests/test_storage_qualification.py) compare four and five hosts,
changed media, conflicting replicas, free space one byte below the floor and fresh readback.
[Wrapper tests](../../tests/test_workload_wrappers.py) use Terraform doubles. Run from upstream
after [publishing the model](publication.md).

```bash
PYTHONPATH=tests python3 -m unittest test_topology test_guest_sizes test_workload_plan \
  test_host_inventory test_cluster_inventory test_check_inventory \
  test_osd_media test_ceph_placement test_pve_storage test_storage_qualification \
  test_hardware_sizing test_workload_capacity test_ceph_capacity test_workload_pool test_outage_analysis \
  test_protected_topology test_topology_comparison test_manager_recovery test_workload_wrappers \
  test_capacity_projection test_requalification
```
