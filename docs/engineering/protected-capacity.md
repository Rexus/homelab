# Check protected capacity

Use this check before provisioning the [cache](../deployment/stage-01-software-intake/README.md)
or [publication worker](../deployment/stage-02-trust/step-15b-verified-intake.md), then after
commissioning, loss and repair. Tier 0 also uses it for the selected host cluster.
It evaluates supplied evidence offline. It cannot grant permissions, collect site data or start a repair.

The [explicit site selection](workload-capacity.md) adds selectable HA and maintenance profiles
to the generated Shared input. Without it, the three-host HA baseline stays in force for hosts.
It cannot support [one-host maintenance with HA](../operations/01-hosting/proxmox-ha.md#node-maintenance).
Use the [pair assessment](implementation-binding.md#screen-a-maintenance-window) for design examples
and the complete pool check for enrolled deployments. Verify actual voters and inventory before work.

## Select the service and restoration plan

In the owning tier, prepare a private `.terraform/protection/<setup>/<environment>/selection.json`
before the first plan. Use `prod` for the default environment. Keep the approved original, its review,
the deployed revisions and all observations in protected site records outside Git.
Restore this file in the persistent CI workspace too. Refresh Shared and the owning tier together.

Read `modelSourcesSHA256` from the generated Shared `scripts/capacity-model.json`.
The [generator](../../scripts/skyview/capacity_projection.py) checks the source hashes, pinned tools,
selected counts, placements and native results in the [publication](../../architecture/generated/manifest.json).
In an upstream checkout use `configurationAssessment.modelSourcesSHA256` from the same publication.
A changed digest requires review against the new model. Preserve the old inputs for earlier incidents.

The following **test fixture** illustrates the fields. Replace the illustrative host identities,
procedure, probes and times with the approved site record. The example grants no approval.
The SLA owner defines all deadlines in seconds from one event. The repository supplies no time targets.

```json
{
  "setup": "cache", "environment": "prod", "claim": "redundant",
  "modelSourcesSHA256": "<published digest>",
  "members": {"cache-1": 2411, "cache-2": 2412},
  "rule": "tier2-cache-separate",
  "hosts": [
    {"nodeName": "node-a", "physicalHostId": "asset-a"},
    {"nodeName": "node-b", "physicalHostId": "asset-b"},
    {"nodeName": "node-c", "physicalHostId": "asset-c"}
  ],
  "restorationPlan": {
    "approvedPlanAndSla": false,
    "scenario": "vm-loss", "affectedService": "cache",
    "responsibleOwner": "test owner", "procedure": "exercise-1",
    "serviceProbe": "probe-function", "protectionProbe": "probe-capacity",
    "sla": {
      "revision": "test", "startEvent": "confirmed fault",
      "serviceDeadlineSeconds": 30, "protectionDeadlineSeconds": 300
    }
  }
}
```

For `cache` and `intake`, also [add the guest request and reusable profiles](guest-handoff.md#approve-the-request)
to this same JSON object before planning. Explicit host pools also require the
[topology, sizing and loss budget](workload-capacity.md#choose-a-topology-once).

Record `approvedPlanAndSla: true` only after the owner accepts the
[restoration plan](../operations/06-resilience/recovery/README.md#plan-for-every-failure).
Set `affectedService` to the setup name. Obtain the eligible node and physical asset pairs from
Tier 0. Check capacity, disks, networks and actual physical independence before listing a host.

| Setup and owner | Selection | Evidence needed after loss |
| --- | --- | --- |
| `cache`, Tier 2 | For `redundant`, list every member and the one Keep Separate rule. Each VM needs a different eligible host. For `standalone`, list one VM and omit `rule`. | A verified survivor can serve the same VIP while the pair has lost protection. A lone cache must recover before serving. |
| `intake`, Tier 1 | Use `standalone`, one `intake-1` key with its selected VMID and no rule. | Check a newly accepted version and independent recovery of the worker. Retained packages cannot demonstrate publication. |
| `hosts`, Tier 0 | Use `ha`, `host-loss`, no `members` or `rule` and either the original three hosts or an [explicit topology](workload-capacity.md). | Reassess voter quorum and affected services. For an explicit pool, retain its applied review and fresh provider inventory for full requalification. |

The admitted design supports a larger cache group if site eligibility, membership, probes and
the deployment inputs support it. Record the change from the reference pair explicitly.
For a guest affected by host loss assess both the host incident and the affected service.
Do not infer a service SLA from the cluster result.

## Review a guest plan

The [deployment wrapper](../../shared/scripts/deploy.sh) checks a private binary plan even
for direct approval, previews and `--terraform-only`. For a retained review, run from the owning
tier. Substitute `intake` for the Tier 1 worker.

```bash
bash scripts/deploy.sh cache --plan-only --plan-file .terraform/plans/review.tfplan
```

Inspect the plan and adjacent `review.tfplan.capacity.json`. Compare the approved member keys and
VMIDs, final names, initial destinations and selected claim. The [gate](../../shared/scripts/check_capacity.py)
checks the full [Terraform plan representation](https://developer.hashicorp.com/terraform/internals/json-format)
on a pipe. It rejects incomplete or unknown required values, inconsistent inputs and final changes,
unexpected guests, linked clones, imports, replacements, deletions and shared physical placement.
A cache group needs distinct effective destinations even when defaults select a common node.
A retained VM may already have moved. Check the planned and actual locations.
Also run the [cache network and disk checks](software-intake-readback.md) where applicable.

Only after approval, replace `--plan-only` with `--terraform-only` to provision the guests
before [collecting independent evidence and releasing configuration](guest-handoff.md#provision-and-inspect).
Supplying the saved binary
applies it without a second prompt. Keep the context and capacity files unchanged.
The wrapper rechecks the binary and selection. Success records `applied.json` beside the selection.
Archive the receipt before the next change. A new apply or destroy retires the prior receipt.
After partial failure [reconcile state](../reference/repository-scripts.md#partial-terraform-apply).
Maintenance and Ansible-only runs do not establish a new plan. Direct Terraform invocations outside
this wrapper do not run the gate. Limit writer access to reviewed execution paths.

## Hand off a protected group to Tier 0

Match `planSHA256` to the reviewed saved **binary** and `bindingSHA256` to the exact bytes
of the approved selection. Retain the independently reviewed digests before apply consumes the plan.
Verify the applied record against both and the successful change record. These hashes identify inputs.
They cannot authenticate a sender or establish site approval.

For a redundant group, review only the `proxmox_ha_protection` map in `applied.json` with Tier 0.
Merge that map by rule name alongside the [HA resources and rules](../deployment/foundation/proxmox/step-1b-cluster-ha.md#separate-redundant-vms).
Never load a consumer's receipt as unrestricted Ansible variables. For other protected groups,
Tier 0 must obtain equivalent complete membership, host and digest evidence from their own plans.
Omit standalone guests from this handoff.

Tier 0 checks the actual writer permission and supplies a separate private
`proxmox_ha_authorizations` map for the write. Follow the
[role input example](../../tier-0/ansible/group_vars/proxmox_ha.yml.example).
Each rule needs matching digests and two independent decisions for this operation. Record
`requestPermitted: true` after validating the approved consumer change. Record `writerAuthorized: true` only
after verifying the Tier 0 writer's authority for that group.
Check mode can omit approvals. The role checks running QEMU identities, current separation and
conflicts before changes. A move can race the check. Repeat [HA readback](../operations/01-hosting/proxmox-ha.md)
afterwards. Never relax separation to restart a member on the survivor.

## Check a current observation

From the tier root, set `SHARED` to the matching Shared checkout. Set `EVIDENCE` to a protected
directory and `AGE` to the approved observation lifetime in seconds. Use one consistent sample.
Preserve the provider responses, probe outputs and timestamps behind each field.
The [executable fixtures](../../tests/test_capacity.py) illustrate all three records.

```bash
scope=.terraform/protection/cache/prod
python3 "$SHARED/scripts/check_capacity.py" observe \
  --selection "$scope/selection.json" --receipt "$scope/applied.json" \
  --observation "$EVIDENCE/current.json" --max-observation-age "$AGE"
```

For the original three-host selection, use the Tier 0 selection and omit `--receipt`.
For an explicit topology, set `scope` to the directory containing the reviewed
[pool and post-apply observation](workload-capacity.md#verify-the-resulting-placement).
Retain the pinned peer files there. Run the host check with the complete pool as its selection.
For a pool using [hardware discovery](workload-capacity.md#capture-the-physical-inventory),
include fresh host and cluster samples in the post-apply observation before hashing it.
During recovery, collect them after the incident starts. No sample may postdate the observation.
Keep the original pool and its pre-change samples with the applied receipt.

```bash
python3 "$SHARED/scripts/check_capacity.py" observe \
  --selection "$scope/pool.json" --observation "$EVIDENCE/current.json" \
  --pool-receipt "$scope/applied.pool.json" --pool-observation "$scope/observed.json" \
  --max-observation-age "$AGE"
```

For renewal, bind `bindingSHA256`, `poolReceiptSHA256` and `poolObservationSHA256` in the
host sample to the exact bytes of `pool.json`, `applied.pool.json` and raw `observed.json`
respectively. The compact `placement.json` cannot replace the provider record. Capture that
record after apply, at or after incident start and no later than the host sample. It must
meet both age limits. The checker repeats the pool review. Missing, stale or mismatched
evidence withholds protection even when service remains verified.

A successful check requires a fresh observation, verified service and all selected capacity.
Each result identifies the binding and sample. Compare `selectedCount` with `remaining`.
The claim is the target.
A degraded or unconfirmed result withholds that claim. A nonzero exit leaves acceptance withheld.
Inspect `remaining`, `serviceQualified` and
`protectionQualified` separately. For a standalone guest, protection means the selected
single-worker recovery posture. It confers no peer or additional failure margin.

Every sample needs `observedAt` with a UTC offset, `bindingSHA256`, `inventoryComplete: true`
and actual `hosts` with their selected node and physical asset identities.
Include `startEventIdentity` for incident evidence. Use JSON booleans. Report true only for
confirmed checks. `recoveryAuthorized` and `safePathConfirmed` are separate prerequisites
for `repairPrerequisitesMet`. Never use that result as a command to perform recovery.

- **VM roots** require the applied `planSHA256` and a sample taken after `appliedAt`.
  Include the complete `proxmox` inventory scoped to the group with `vmid`, `name`, `node`,
  `type: "qemu"`, `template: false`, and `status` of `running` or `stopped`. Absence can
  count as loss only after complete discovery. Include each occupied host once.
  Verify `independentDisk`, `networkVerified` and `storageHealthy` per guest, and
  `recoveryInputsVerified` for the service.
- **Cache** needs a `vipOwner` boolean on each VM, one running owner and confirmed
  `sameVip`, `coldRetrieval`, `denial` and `noBypass`. Check `policyChecked` on each member.
  For redundancy also check `takeoverReady` per member and include the
  [complete HA observation](implementation-binding.md#check-a-protected-vm-group) as `ha`.
  Check the selected rule name and all touching rules, assignments, fencing and supervision.
- **Publication** requires `workspaceMounted`, `authorizedWriter`, `freshPublication`,
  `readerVerified`, `invalidRefused` and a separate `independentRecovery` check.
- **Hosts** require an `online` and `caughtUp` flag on each selected host, including lost members.
  Check `quorate`, `writerSafe`, `storageAvailable`, `networkAvailable` and
  `affectedServicesVerified`. Full protection also needs every host online and caught up,
  `fencingConfirmed`, `placementVerified`, `storageHealthy` and `capacityVerified`.
  The original selection assumes one vote per host. For an explicit pool, report `externalVotes`
  in both samples as a map from voting domain to observed Boolean reachability. Count only live
  voters and each domain's own qualified witness against its configured quorum. To renew
  protection, each domain must also retain quorum after `requiredHostLosses` further losses
  plus one planned absence for the maintenance profile.

## Assess an incident

Add `--incident "$EVIDENCE/incident.json"` to the observation command. Supply
`--service-observation` and `--protection-observation` with the original retained JSON files
when the first confirmed times differ from the current sample. Keep the original incident start.
Record `scenario`, `affectedService`, `startEvent`, `startEventIdentity`, `startedAt` and
the current sample's `observedAt`. Include `service` and `protection` objects.

For a sized host pool, list the distinct commissioned nodes that failed in `failedHosts`.
During [interrupted host maintenance](../operations/01-hosting/proxmox-ha.md#interrupted-host-maintenance),
also record `maintenanceTarget` as a distinct approved node on the maintenance profile.
Omit that field for an ordinary failure. The first-return observation must explicitly
show `releasedForPlacement: false` on the target. Exclude its vote even if it is online.
At full requalification any explicitly withheld release still blocks protection.
Restoring the first host cannot authorize resuming work.
Add a `firstHost` milestone with `nodeName` from that list and `probe: "first-host-return"`.
Supply `--first-host-observation` for the retained sample at return. The host must be `online`,
`caughtUp` and `releasedForPlacement` with current quorum, safe writer, fencing, storage and
network confirmed. Other repairs may still be open. The SLA's `firstHostDeadlineSeconds`
governs this return independently of service. Full protection cannot predate first return.

If the first protection sample used a different provider record, pass the matching
`--protection-pool-receipt` and `--protection-pool-observation` with `--protection-observation`.
Otherwise the current pair must also match the retained sample. A later healthy result
cannot establish an earlier return.

### Ceph management and first return

For a sized Ceph pool, record **continuous management** as a separate `management`
milestone using probe `ceph-management-continuity`. Use the same event, service,
SLA revision and common evidence fields as the other milestones. Set `continuous: true`
and `verifiedAt` equal to `startedAt` only with evidence for the entire interval.
The digest references the interval observation collected at the current `observedAt`.
Use `--management-observation` for a separate host observation at that same instant
or include the interval in the current host observation.

For every selected domain record `cephManagement[domain]`. Identify an online
`activeHost` outside the failed and drained set. Match `since` to `startedAt` and
`through` to the current `observedAt`. The probe must establish `available: true`,
`probePassed: true`, `uninterrupted: true` and `missedSamples: 0`. Keep the underlying
monitoring records for owner review. A gap leaves the result open. A confirmed
interruption remains a miss even after a successful takeover.

At first safe return, pin the approved `poolReceiptSHA256` in that host observation.
For each Ceph datastore, record `cephRebuild[datastore]` with the sorted
`survivingHosts` running eligible OSDs, measured `rebuildLogicalGiB` after reserves
and `headroomVerified: true` backed by the [raw space check](workload-capacity.md#read-the-storage-budgets).
Include the first failed host only if it has returned to the storage population.
Keep the maintenance target and any other failed members out. Verify capacity
for every copy against the reviewed demand. Full protection still requires
independent evidence of clean placement, complete membership and renewal.

### Assess the incident

For each milestone, repeat the event identity and affected service. Match `slaRevision` to
the approved plan and use its service and protection probes for those milestones.
Record `verified`, `stillOutstanding`, `priorMiss` and `evidenceRef`.
For a completed milestone, use the SHA-256 of that exact observation as the reference and its
timestamp as `verifiedAt`, except for the management interval above. Record `continuous: true` only for demonstrated uninterrupted service
at the start event. This requires a verified survivor in the loss sample. The sole worker has no peer.
For an outstanding milestone retain the evidence reference, omit `verifiedAt`
and record the confirmed outstanding state. Carry earlier misses forward.

The [SLA check](../../shared/scripts/check_restoration.py) reports `met`, `missed` or `open`
for service and protection. For a sized host pool also inspect `sla.firstHostVerdict`.
With Ceph, inspect `sla.managementVerdict` and the [management recovery cases](../../tests/test_manager_recovery.py).
All applicable milestones must pass for the incident to meet its SLA. Late technical recovery
cannot erase a miss. Without an incident, the current result reports `not-assessed` for timing.
A standalone SLA check can identify a miss but cannot establish timely return without the technical
observations. Operator review must establish the provenance, completeness and integrity of the
private records and the owner's acceptance. The [renewal fixtures](../../tests/test_requalification.py)
exercise these distinctions using synthetic observations. They provide no site evidence.
