# Select host topology and check combined workload capacity

Use this check when multiple Terraform roots share the same physical capacity. Start with the
[decision view](../reference/capabilities/04-hosting/05-availability.md#check-the-whole-workload).
The operator needs one answer for all participating roots and their surviving resources.

| Selection | Healthy population | Cases that must fit |
| --- | --- | --- |
| `ha` | At least three distinct, eligible hosts | Healthy placement and every single loss |
| `maintenance` | At least four distinct, eligible hosts | All HA cases, every drain and each further single loss from that same evacuation |

For five maintenance hosts, expect five losses, five drains and twenty interrupted drains.
A ten-host pool stays at ten. An unplanned loss during maintenance stops the rollout.
[Restore and requalify](../operations/01-hosting/proxmox-ha.md#interrupted-host-maintenance)
before continuing. Preserve the service and protection milestones in each owner's SLA plan.

## Choose a topology once

1. From the upstream checkout, start with the private [host selection](protected-capacity.md#select-the-service-and-restoration-plan).
   Use `setup` of `hosts`, `claim` of `ha`, the environment, current `modelSourcesSHA256`,
   the approved host-loss restoration plan and the complete `hosts` array. Each host maps
   one `nodeName` to an independent `physicalHostId`. Add one field such as
   `"topology": {"profile": "maintenance", "hostCount": 5}`. Keep site identities outside Git.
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
   carries the published floors, legacy baseline count, model digest and single-loss budget.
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

## Record the complete pool

Keep `pool.json` in the owning tier under `.terraform/protection/<setup>/<environment>/`.
Talos uses `kubernetes/prod`. The table lists **additional** fields on the approved hosts document.
Use a single protected change window covering all roots. Acquire the site's exclusive change
authority before review and retain it through readback. The scripts do not lock other repositories.
If another writer changes demand, restart review with a fresh inventory and peer exports.

| Field | Source and check |
| --- | --- |
| `observedAt`, `maxAgeSeconds` | Time with timezone and approved positive age limit for inventory and every plan. Future or stale inputs block review. |
| `inventoryComplete`, `exclusiveChange` | Set both true only after reconciling all residents, reserved demand and in-flight work, and excluding concurrent changes across the pool. Owner declarations require independent evidence. |
| `limits` | Key by actual node name. Supply observed `physicalHostId`, `online`, `pathsVerified`, `networks`, `storage`, `capacity` and `reserved`. Every host must be qualified. Networks are SDN VNet names or bridge names with an optional `:VLAN` suffix. |
| `capacity`, `reserved` per host | Use integral `cpu` in schedulable vCPU units, `memoryMiB` and `localGiB`. Deduct platform overhead, safety margins, metadata, temporary copies and other committed reserves once. Count all modeled guests separately. |
| `voting` | Include `cluster` and each other host voting domain. Each has distinct `nodes`, a fixed `quorum` and Boolean `externalVote`. Credit one external vote only with `externalVoteQualified` true and independent evidence of availability in every case. |
| `storage` | Key by actual datastore ID, including auxiliary storage. Require `qualified` for every backing. Record independent accessibility, I/O, recovery and worst-case usable capacity with the provider. See below. |
| `workloads` | Key by string VMID across all roots. For each, provide `root` such as `tier-0/kubernetes`, exact Terraform `address`, `eligibleHosts`, `canEvacuate` and `canRestart`. Restrict eligibility for devices, permitted paths, affinity and recovery dependencies. |
| `groups` | Map each additional protection group to distinct string `members`, positive `minimumSurvivors`, `voters` and `quorum`. Use `[]` and `0` for nonvoting groups. Use `{}` when none are required. The checker adds groups for selected redundant guests and Talos voters from the plans. |
| `peerPlans` | Key each other root by `tier-N/setup`. Each entry has a sibling JSON `file` and the approved file's lowercase `sha256`. Supply `{}` for a single root. The current root comes from Terraform directly. |

For shared and external storage, set `kind` to `shared` or `external`. Supply `capacityGiB`
and `reservedGiB` on each independently budgeted datastore. Account for aliased backing capacity
only once by allocating disjoint budgets. Shared storage also requires the distinct
`replicaHosts` protecting this data and a positive `minimumOnline`. Use a demonstrated worst-case
replica placement, never a count of disks. For `local` storage, the host budget applies to one
local datastore per destination. Require `recoveryVerified` for a proven independent recovery
path. A matching datastore name on a second host cannot establish recovery. Reserve EFI, TPM,
initialization, installation media and any recovery copies outside the summed VM data disks.

The host and replica checks remove up to one or two of the domain's own hosts according to the
profile. The voting denominator stays fixed. Four ordinary votes require three, so maintenance
plus loss would leave too few votes. A qualified voting arrangement still has to pass placement.
Three separated voters cannot all restart separately on two remaining hosts.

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

The [plan projection](../../shared/scripts/workload_plan.py) includes no-ops, CPU cores
times sockets, dedicated memory, disks by datastore, auxiliary stores, NIC attachment and
voter roles. It rejects incomplete, unknown or ambiguous required values, destructive changes
and unsupported roots such as mixed container inventories. Use approved full plans for managed
guests. Account separately for overhead and non-VM reservations. If an affected workload
cannot be represented or its recovery cannot be checked, withhold approval.

Put the reviewed peer projections beside the consuming pool file and pin their digests.
Use the tier's normal [guest](../../shared/scripts/deploy.sh) or
[Kubernetes](../../shared/scripts/kubernetes-cluster.sh) plan path. Both call the
[combined check](../../shared/scripts/check_workload.py) on the current binary plan.
It checks exact membership across all projections and saves `<plan>.pool.json` privately.
Review the binary, net budgets, baseline placement, `losses`, `drains`, `evacuationTargets`
and `restartTargets` before an authorized change. Regenerate any pre-upgrade Kubernetes
binary with `bash scripts/kubernetes-cluster.sh plan` because its review context is missing.

The [placement search](../../shared/scripts/workload_capacity.py) keeps unaffected guests
fixed and tries simultaneous placements for every displaced guest. It checks group survival
and quorum **before** restart and separation on each resulting assignment. A single evacuation
must work for every subsequent loss. An exhausted search is inconclusive and blocks apply.
The wrappers recheck the plan, peer hashes, current pool and decision before applying.
A successful provider apply retains the exact reviewed receipt as `applied.pool.json` beside
the pool. Keep it with the original plans, deployment revision, owner approvals and change record.

## Verify the resulting placement

Collect independent provider inventory after apply. In `observed.json` supply
`receiptSHA256` for the retained file, `appliedAt`, `observedAt`, `inventoryComplete`,
the newly observed `limits`, `storage` and `voting`, and the complete `guests` array.
For each guest report the same normalized fields as the workload projection except the
Terraform address, plus `running`. Read actual VMID, name, node, resources, networks, disks
and applicable voter role from the providers. Do not copy planned values into observations.

```bash
python3 "$shared/scripts/check_workload.py" observe \
  --pool "$directory/pool.json" --receipt "$directory/applied.pool.json" \
  --observation "$directory/observed.json" --output "$directory/placement.json"
```

A match records only the supplied inventory comparison within the approved window. A new
placement or provider budget needs a new review. Verify live quorum, actual HA enrollment,
fencing, recovery media, traffic, application membership, service continuity and restoration
separately. Record the owner's intended-use decision under `HL-VAL-PLATFORM-TOPOLOGY`.

## Reproduce the repository checks

The [native fixture](../../tests/fixtures/CombinedCapacityProbe.sysml) exercises 20 predicates.
The [pool fixture](../../tests/test_workload_pool.py) supplies a synthetic five-host example
with a VM pair, three voters and a worker. It also checks a three-host HA selection, a four-host
voting refusal, insufficient storage and roots that fit separately but exceed a shared budget.
[Wrapper tests](../../tests/test_workload_wrappers.py) use Terraform doubles. Run from upstream
after [publishing the model](publication.md).

```bash
PYTHONPATH=tests python3 -m unittest test_topology test_workload_plan test_workload_capacity \
  test_workload_pool test_workload_wrappers test_capacity_projection
```
