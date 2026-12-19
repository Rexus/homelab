# Proxmox failover, redundancy and HA

Keep selected guests recoverable after host failure and maintain the hosts within the
service's accepted interruption target. VM-level HA automatically restarts a guest.
Application-level HA uses active-active or active-passive members and their native
failover/data protocol. Accept the measured interruption and recovery point for the service.

<a id="figure-availability-cases"></a>

![Planned live migration, HA restart and application failover](../../reference/diagrams/availability-cases.svg)

**Workflow** — *Figure 1. Planned migration transfers a running VM while both hosts work.
Host failure requires safe fencing and a fresh boot. Application failover uses an already
running replica.* The strips show source and survivor hosts, with cluster quorum, accessible
storage and spare capacity supplied by the wider deployment. They omit the complete voting topology.
[Availability design](../../reference/capabilities/04-hosting/05-availability.md) ·
[Foundation installation](../../deployment/foundation/proxmox/step-1b-cluster-ha.md) ·
[Exact GUI and API fields](../../reference/proxmox-ha.md)

[Native availability scenarios](../../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
trace the three mechanisms and the target placement qualification.

The [before, during and after behavior views](../../reference/capabilities/04-hosting/05-availability.md#availability-behavior-views)
follow the same guest through a planned move or a fenced restart and show how a running member
serves requests during application failover.

**Configuration lives in `<prefix>-tier-0/ansible/group_vars/proxmox_ha.yml`.**
Terraform inputs in each owning tier select initial VM placement. The Tier 0 HA playbook
maintains enrollment and placement rules for the existing guests.

## Find a task

- [Configure or update HA through IaC](#configure-through-iac)
- [Read quorum and fencing status](#read-status)
- [Choose retries and requested state](#resource-policy)
- [Keep guests on eligible hosts](#node-affinity)
- [Keep replicas separate](#resource-affinity)
- [Choose failback and balancing](#scheduling)
- [Move a running VM](#live-migration)
- [Maintain one host](#node-maintenance)
  - [Recover an unexpected host loss during maintenance](#interrupted-host-maintenance)
- [Disarm and re-arm the whole cluster](#cluster-maintenance)
- [Recover an error or waiting resource](#failed-recovery)
- [Remove a rule or HA enrollment](#undo)

<a id="configure-through-iac"></a>

## How do I configure or update HA through IaC?

Complete foundation cluster, storage and fencing qualification first. Retain independent
console access and backups. Every eligible target needs all guest disks, equivalent networks,
a compatible CPU/device configuration and room for the recovered workload.
[Preparation and mobility checks](../../deployment/foundation/proxmox/step-1b-cluster-ha.md#make-guests-movable)

Use the dedicated HA identity described in the API guide. HA administration uses
`Sys.Audit`, `Sys.Console` and `VM.Audit` for cluster control and VM lookup. `Sys.Console`
grants host-console authority. Keep that
credential with the approved HA controller inputs.
[HA automation identity](../../deployment/foundation/proxmox/api-access.md#ha-automation-identity)

### 1. Initialize the local inputs

Run from **`<prefix>-tier-0/` on the approved execution host**.

```bash
bash scripts/init-local-files.sh --setup proxmox-ha
```

### 2. Edit the selected resources and rules

Edit **Tier 0 `ansible/group_vars/proxmox_ha.yml`**. Use the shipped example for the
module's supported structure. Resource keys select exact existing Proxmox guest names.
Use `vmid` when names are ambiguous. Rule members reference those local resource keys.

For the existing **Tier 0 control-plane set**, merge this selection into **`proxmox_ha.yml`**.
Keep existing resource/rule entries. Another cluster needs its own rule and members.

```yaml
proxmox_ha_resources:
  k8ctl-1: {}
  k8ctl-2: {}
  k8ctl-3: {}

proxmox_ha_rules:
  tier0-control-plane-separate:
    type: resource-affinity
    affinity: negative
    resources: [k8ctl-1, k8ctl-2, k8ctl-3]
```

Each resource defaults to `hastate: started`, `max_restart: 1` and `max_relocate: 1`.
`state: present` manages HA membership, and `state: absent` removes it. Omitted entries
are left unmanaged. The playbook changes existing guests' HA policy and can trigger moves.

Supply [the reviewed group and separate write approval](../../engineering/protected-capacity.md#hand-off-a-protected-group-to-tier-0)
for each enabled Keep Separate rule, including the control-plane example. Supply the complete
`proxmox_ha_protection` map for check mode. For an authorized write include Tier 0's matching
`proxmox_ha_authorizations` in its private inputs and retire that approval after use.

For redundant members, select **Keep Separate / negative resource affinity**. Add a
strict node rule only when a real hardware, storage or security requirement limits the hosts.
Use one equal-priority host set when combining node and resource affinity.
[Input example](../../../tier-0/ansible/group_vars/proxmox_ha.yml.example) ·
[Rule effects](#resource-affinity)

<a id="apply-ha-policy"></a>

### 3. Apply the selected policy

Run from **`<prefix>-tier-0/`** using the configured dedicated HA identity.
Enter the verified HTTPS API root, the dedicated token ID and its secret when prompted.
The subshell confines these credentials to this invocation. System CA trust or the accepted
`PROXMOX_CA_FILE` must validate that endpoint.

```bash
(
  read -r -p 'Proxmox API root (example https://pve01.example.com:8006): ' PROXMOX_API_URL
  read -r -p 'HA token ID (example ha-automation@pve!manage): ' PROXMOX_API_TOKEN_ID
  read -r -s -p 'HA token secret: ' PROXMOX_API_TOKEN_SECRET
  printf '\n'
  export PROXMOX_API_URL PROXMOX_API_TOKEN_ID PROXMOX_API_TOKEN_SECRET
  unset PROXMOX_VE_ENDPOINT PROXMOX_VE_API_TOKEN
  ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i ansible/inventory/hosts.yml \
    ansible/playbooks/proxmox-ha.yml -e @ansible/group_vars/proxmox_ha.yml
)
```

Optional `--check` validates inputs, selected VM identities and existing rules. It leaves
enrollment/placement changes for the normal run, whose actual result must be checked below.

In **Tier 0 CI**, supply the same accepted HA variables through protected secret inputs
and run the playbook directly.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/proxmox-ha.yml -e @ansible/group_vars/proxmox_ha.yml
```

Use one consistent credential convention if normalized `PROXMOX_VE_*` variables also exist.
[HA playbook](../../../tier-0/ansible/playbooks/proxmox-ha.yml)

### 4. Verify actual placement and service health

Open **Datacenter > HA > Resources** and **Affinity Rules**. Require the requested
guests, active conflict-free rules and the expected physical separation.

Run in **an authorized Proxmox host shell** for a read-only cluster view. [1]

```bash
pvecm status
ha-manager status
ha-manager config
ha-manager rules config
```

Test the actual service endpoint, replication/quorum and data access. Record a controlled
failure result before relying on automatic recovery. Update the owning tier's placement
record after migration and inspect its Terraform preview for unexpected replacement.
[Failure test and acceptance record](../../deployment/foundation/proxmox/failover.md#verify-the-result)

<a id="read-status"></a>

## What should quorum and fencing show?

1. Open **Datacenter > HA**. Require quorum and current CRM/LRM timestamps.
2. Check the fencing line and enrolled resource states. The screenshot's
   **standby / CRM watchdog standby** can appear before active HA work exists.
3. With active HA resources, investigate unexpected standby, stale status or a
   disarmed cluster before claiming host-failure protection. [2]

<a id="figure-fenced-recovery"></a>

The [platform realization model](../../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml) requires safe fencing and the complete
resource set before another host can restart the guest. The figure below shows what to check
before and after that transfer.


<a id="reference-what-should-quorum-and-fencing-show"></a>

```mermaid
%%{init: {"fontFamily":"Arial, sans-serif","flowchart":{"nodeSpacing":12,"rankSpacing":18,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":16}},"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px"},"sequence":{"actorFontSize":14,"messageFontSize":14,"noteFontSize":14}}}%%
sequenceDiagram
  participant Source as Source host
  participant HA as Quorate HA controller
  participant Target as Eligible survivor
  Source--xHA: Host becomes unreachable
  HA->>HA: Establish safe fencing
  HA->>Target: Assign original guest and disks
  Target->>Target: Boot and recover application
  Target-->>HA: Report running state
```

**Workflow** — *Figure 2. Fencing prevents concurrent ownership before recovery starts.*
An unreachable host can still have storage access. Let HA establish safe ownership before
starting the original disks elsewhere. [Fencing and status implementation][2]

The planned [fenced restart readback case](../../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml)
checks current CRM assignment and target LRM state against the original VMID and a single active
instance. Use the independent client and data probes to qualify service recovery.

The model requires positive fencing evidence and an eligible target with all original resources before starting the same guest elsewhere.
[Proxmox HA behavior and planned assessment](../../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml).

<a id="resource-policy"></a>

## How do retries and requested state affect recovery?

Set `hastate`, `max_restart`, `max_relocate` and `comment` in **`proxmox_ha_resources`**,
then rerun the HA playbook.
In the GUI, the equivalent controls are **Resources > Add/Edit**. Begin qualification
with `Max. Restart = 1`, `Max. Relocate = 1` and `Request State = started`.
Use **Comment** for the service owner and recovery-runbook location. [3]


<a id="reference-how-do-retries-and-requested-state-affect-recovery"></a>

```mermaid
%%{init: {"theme":"base","fontFamily":"Arial, sans-serif","flowchart":{"nodeSpacing":12,"rankSpacing":18,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":16}},"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px","lineColor":"#627581","edgeLabelBackground":"#f8fafc"}}}%%
flowchart LR
  Start["Start fails"] --> Local["Local retry<br/>Max. Restart"]
  Local -->|Still failing| Other["Try eligible host<br/>Max. Relocate"]
  Other -->|Attempts exhausted| Error["HA error<br/>Repair required"]
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef action fill:#fcebdc,stroke:#a16c43,color:#5b3921
  classDef fault fill:#fce8e6,stroke:#a3453d,color:#652c28
  class Start,Error fault
  class Local,Other action
```

**Workflow** — *Figure 3. Retry limits apply to failed starts.* Raising them can extend
the time spent on a persistent failure. [Resource schema and exact state meanings](../../reference/proxmox-ha.md#resources)

The model distinguishes an initial fenced transfer from retries after a failed start. A retry or relocation still needs safe ownership and the applicable attempt budget.
[Proxmox HA behavior and planned assessment](../../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml).

To stop an enrolled guest for service work, set **Request State = stopped** and wait
for observed `stopped`. Set `started` when ready. Use `disabled` during HA error repair.
Keep the IaC input aligned with any temporary GUI/CLI override before the next run. [3]

<a id="node-affinity"></a>

## How do I select preferred or permitted hosts?

1. Edit the preferred/restricted node list in **`proxmox_ha_rules`**. Set
   `type: node-affinity`, selected resource keys, `nodes` and `strict`.
2. For the GUI equivalent, open **HA > Affinity Rules > Add > Node Affinity**.
   Choose **Prefer Nodes / positive** for a preference/allow list. **Avoid Nodes / negative**
   uses the GUI with the current collection, whose node-rule module supports preferred lists.
3. Use **Strict** for a mandatory restriction. With it clear, HA can fall back when
   the preferred placement is unavailable. Higher positive-rule priority wins.
4. Apply and inspect the rule's enabled/state result. Equal priorities preserve a
   common eligible set. Negative node rules have no priorities. [4]


<a id="reference-how-do-i-select-preferred-or-permitted-hosts"></a>

```mermaid
%%{init: {"theme":"base","fontFamily":"Arial, sans-serif","flowchart":{"nodeSpacing":12,"rankSpacing":18,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":16}},"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px","lineColor":"#627581","edgeLabelBackground":"#f8fafc"}}}%%
flowchart LR
  VM["HA resource"] --> Rule["Node affinity"]
  Rule -->|Positive| Prefer["Selected hosts<br/>Prefer / require"]
  Rule -->|Negative| Avoid["Selected hosts<br/>Avoid / exclude"]
  Prefer -. Strict off .-> Fallback["Fallback permitted"]
  Avoid -. Strict off .-> Fallback
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef policy fill:#f4dce9,stroke:#955076,color:#57253f,stroke-dasharray:3 3
  classDef action fill:#fcebdc,stroke:#a16c43,color:#5b3921
  class VM control
  class Rule,Prefer,Avoid policy
  class Fallback action
```

**Workflow** — *Figure 4. Strictness changes a preference into a placement limit.*
Use a strict rule to keep a device-bound VM on compatible hosts. If every allowed host
fails, recovery waits. [Node-affinity field reference](../../reference/proxmox-ha.md#affinity-rules)

<a id="resource-affinity"></a>

[Target eligibility case](../../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
records how actual rule readback, original resources and capacity affect a target.
The [native HA decision checks](../../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml)
distinguish soft preference or avoidance from strict node limits and verify Keep Together or
Keep Separate against the observed physical hosts.

## How do I keep Kubernetes VMs or service replicas separate?

Apply the [Platform policy](../../deployment/foundation/proxmox/step-1b-cluster-ha.md#separate-redundant-vms)
to every group claiming redundancy or HA. Check [effective protection](../../engineering/implementation-binding.md#platform-vm-protection)
for the complete group after every membership or placement change.

For Kubernetes, use the [field-by-field control-plane setup](../../deployment/stage-04-kubernetes/step-9b-proxmox-ha.md)
for the complete YAML and each Proxmox dialog field. Keep these as separate resource sets in
**Tier 0 `ansible/group_vars/proxmox_ha.yml`**:

| Cluster | Resource keys | Separation rule ID |
| --- | --- | --- |
| Tier 0 control | `k8ctl-1`, `k8ctl-2`, `k8ctl-3` | `tier0-control-plane-separate` |
| Tier 1 platform | `pctl-1`, `pctl-2`, `pctl-3` | `tier1-control-plane-separate` |
| Tier 2 workload | `wctl-1`, `wctl-2`, `wctl-3` | `tier2-control-plane-separate` |

These names come from the [Tier 0](../../../tier-0/terraform/deployments/kubernetes/terraform.tfvars.example),
[Tier 1](../../../tier-1/terraform/deployments/kubernetes/terraform.tfvars.example) and
[Tier 2](../../../tier-2/terraform/deployments/kubernetes/terraform.tfvars.example) starters.
Use the actual existing names; create each rule only after its cluster exists. Each cluster gets
its own rule, rather than one nine-member separation rule. Worker policies are separate selections.

For another service's replica set:

1. Set distinct physical hosts in the owning Terraform deployment for initial creation.
2. Enroll the existing VMIDs through **`proxmox_ha_resources`**.
3. Add a **resource-affinity** rule with **negative / Keep Separate** for each replica
   set whose host-failure separation must be maintained. For Kubernetes, use one rule
   per cluster's control-plane voters. Give worker sets their own policy according to
   available hosts and the intended failure budget. Check actual physical placement.
4. Retain the application's own replication, endpoint failover and quorum checks. [5]


<a id="reference-how-do-i-keep-kubernetes-vms-or-service-replicas-separate"></a>

```mermaid
%%{init: {"theme":"base","fontFamily":"Arial, sans-serif","flowchart":{"nodeSpacing":12,"rankSpacing":18,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":16}},"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px","lineColor":"#627581","edgeLabelBackground":"#f8fafc"}}}%%
flowchart LR
  subgraph Together["Keep Together"]
    direction TB
    subgraph HostA["Host A"]
      direction TB
      A["Member A"]
      B["Member B"]
      A ~~~ B
    end
  end
  subgraph Separate["Keep Separate"]
    direction LR
    subgraph HostB["Host B"]
      C["Member A"]
    end
    subgraph HostC["Host C"]
      D["Member B"]
    end
    HostB ~~~ HostC
  end
  Together ~~~ Separate
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  class A,B,C,D control
  class HostA,HostB,HostC runtime
  class Together,Separate group
```

**Workflow** — *Figure 5. Together shares a host failure domain. Separate preserves distinct hosts.*
Each inner solid frame represents a physical host. The illustrated members represent an operator-selected
rule, which can move existing guests when applied. [Resource-affinity semantics][5]

For **three control-plane VMs on three hosts**, hard separation leaves one VM waiting
after one host fails. The surviving two can maintain a healthy three-member etcd cluster's
quorum. Recovering all three while preserving separation needs a **fourth eligible host**
with usable disks, networks and resources. Record the intended degraded state before testing.
[Worked failure and capacity cases](../../deployment/foundation/proxmox/failover.md)

Kubernetes pod anti-affinity/topology spread controls placement across Kubernetes nodes.
Their distinct node names alone establish no physical-host separation. Proxmox resource
anti-affinity preserves physical separation of their node VMs. Maintain both levels for
the selected application's requirements. Recheck N+1 headroom when adding replicas or
increasing VM sizes. [Scaling and availability design](../../reference/capabilities/04-hosting/05-availability.md)

<a id="scheduling"></a>

## Should guests return or rebalance when a host comes back?

The current native module leaves **Failback**, **Auto-Rebalance** and CRS settings to
the Proxmox GUI. Record these cluster choices with the operating configuration.

1. In **Resources > Edit**, choose **Failback** when a resource should return toward
   its higher-priority node. Clear it to stop priority-driven return. Review automatic
   rebalancing and maintenance or shutdown return separately when approval must precede a move.
2. On 9.2+, open **HA > CRS Settings**. Qualify **Dynamic Load** with
   **Automatic Rebalance**, keeping the default threshold, duration, improvement and
   algorithm initially. Enable each movable resource's **Auto-Rebalance** flag.
3. Keep a repaired host in maintenance until its health checks pass. Review both
   priority-driven failback and load-driven moves after rejoining. [3][6]


<a id="reference-should-guests-return-or-rebalance-when-a-host-comes-back"></a>

```mermaid
%%{init: {"theme":"base","fontFamily":"Arial, sans-serif","flowchart":{"nodeSpacing":12,"rankSpacing":18,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":16}},"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px","lineColor":"#627581","edgeLabelBackground":"#f8fafc"}}}%%
flowchart LR
  Return["Host healthy again"] --> Priority["Failback<br/>Preferred host"]
  Load["Sustained imbalance"] --> CRS["CRS + resource<br/>Auto-Rebalance"]
  Priority --> Move["Eligible migration"]
  CRS --> Move
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef action fill:#fcebdc,stroke:#a16c43,color:#5b3921
  classDef policy fill:#f4dce9,stroke:#955076,color:#57253f,stroke-dasharray:3 3
  class Return,Load,Move action
  class Priority,CRS policy
```

**Workflow** — *Figure 6. Priority and measured load can independently cause placement changes.*
Each move must satisfy affinity and mobility requirements.
[CRS values and shutdown policies](../../reference/proxmox-ha.md#scheduling-and-maintenance)

[![Priority failback and periodic CRS rebalancing share the migration eligibility check](../../../architecture/generated/resilience/PlatformPostRejoinPlacement.svg)](../../../architecture/generated/resilience/PlatformPostRejoinPlacement.svg)

**Design view.** Priority failback can move a running guest to a higher-priority host.
Periodic CRS rebalancing can move allowed resources when the load conditions are met.
Both depend on effective affinity, available resources and an eligible destination.
Record the selected controls after reading them back on the actual cluster.
In SkyView, open [PlatformAvailabilityScenarios.sysml](../../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
and select **Availability | Placement after a host rejoins**.

<a id="live-migration"></a>

## How do I move a running HA VM?

1. Verify destination disks, network, CPU compatibility and capacity. Both hosts
   must be reachable for the live-memory transfer in Figure 1. [7]
2. In **VM > Migrate**, select a permitted destination and online migration.
   For HA resources, the native CLI equivalent runs in **an authorized Proxmox host shell**. [1]

   ```bash
   read -r -p 'HA VMID: ' HA_VMID
   read -r -p 'Destination Proxmox node: ' HA_TARGET
   ha-manager migrate "vm:$HA_VMID" "$HA_TARGET"
   ```

3. Require a completed task, exactly one running instance and working service/data
   access. Preserve the original VMID and tier state. Compare the owner's Terraform
   preview before its next apply.

<a id="node-maintenance"></a>

## How do I maintain one host?

Keep cluster HA armed while Tier 0 evacuates one host for approved work. Start from a
healthy pool with **at least four independent, eligible hosts**. Taking one of three
offline would deliberately leave just two. Defer the work if the pool is degraded or
the [maintenance checks](../../reference/capabilities/04-hosting/05-availability.md#planned-host-maintenance)
fail. [Cluster-wide disarm](#cluster-maintenance) suspends protection and requires a separate decision.

[![One of four Proxmox hosts drains while three remain eligible](../../../architecture/generated/platform/hosting/HostMaintenanceWindow.svg)](../../../architecture/generated/platform/hosting/HostMaintenanceWindow.svg)

**Design view.** *Any one of the four hosts can be the maintenance target. Check the
remaining three before taking it offline. Restore the full pool and verify protection
before the next drain.*
In SkyView, open [FourHostMaintenance.sysml](../../../architecture/model/configurations/FourHostMaintenance.sysml)
and select **Shared Platform | Maintain one host with HA**.

1. Confirm the approved host and window, independent console access, backups and the
   [owner and SLA for recovery](../06-resilience/recovery/README.md#plan-for-every-failure).
   Review [quorum and fencing](#read-status) and the actual guest placements and rules.
   Use the [combined workload check](../../engineering/workload-capacity.md) to test
   every combination of further losses up to the SLA budget from the same evacuation.
   In the [outage report](../../engineering/workload-capacity.md#read-the-outage-report),
   inspect the target's complete `drains` entry. A passing `drainStatus` covers the
   evacuation alone. Require the entire window and the full selection to pass.
   If the pool uses discovery, [collect current host and cluster evidence](../../engineering/workload-capacity.md#capture-the-physical-inventory)
   before the drain. Resolve any changed server, disk, adapter or daemon placement first.
   Verify [surviving CPU, RAM and disk space](../../reference/capabilities/04-hosting/05-availability.md#size-the-surviving-hardware)
   with growth and protected reserves. Check cluster, storage
   and service quorum, safe writes, network paths, peer separation and capacity for all
   required restarts together. **Stop** on a failed check, missing or stale evidence,
   an active drain or a blocked move.

   **Keep the four-host Ceph example on hold.** A drain plus a failure leaves only
   two of the three required MON votes and can leave one replica where two are required.
   Check [storage eligibility](../../engineering/workload-capacity.md#qualify-ceph-backing)
   and [compare maintenance topologies](../../engineering/workload-capacity.md#compare-maintenance-topologies)
   before proceeding. Either order of losing the manager pair breaks the continuous
   management requirement, even in a larger pool. Start recording availability
   before the drain and retain coverage through recovery.
   Verify the Ceph manager pair separately from Proxmox HA managers.
   On `pve01` and `pve02`, confirm one active Ceph manager and one ready standby.
   Either host can hold the active role.

2. From **an authorized Proxmox shell on a host that will stay online**, enter the
   approved node name from `pvecm nodes` (for example, `pve04`). [1][8]

   ```bash
   read -r -p 'Proxmox node to maintain: ' HA_NODE
   ha-manager crm-command node-maintenance enable "$HA_NODE"
   ha-manager status
   ```

3. Wait for HA resources to move, workers to finish and the target's local HA manager
   to release its watchdog. Look for `watchdog closed (disabled)` in the target's
   `pve-ha-lrm` log for this drain. The `maintenance` label can appear earlier. [8]
   Check the full guest list and handle non-HA guests through their owner's procedure.
   Compare the actual placement with the plan. Verify peer separation, service health,
   active HA and recovery capacity before and throughout the approved work. If a check
   fails, suspend planned work until the cause is resolved and protection reverified.
   If another host fails, follow the
   [interrupted maintenance procedure](#interrupted-host-maintenance) immediately.
4. On return, verify hardware, storage, networks, cluster membership and data catch-up. In the
   **same host shell**, release maintenance and inspect the resulting moves. [8]

   ```bash
   ha-manager crm-command node-maintenance disable "$HA_NODE"
   ha-manager status
   ```

5. Confirm the host is eligible again, HA is armed and the full pool has quorum and
   recovery headroom. Record the observed placements, replica health, data access and
   endpoint checks. Repeat the admission checks for the next host only after this one passes.

[Host updates](../02-software-intake/host-updates.md#how-are-proxmox-updates-installed)

<a id="interrupted-host-maintenance"></a>

### What if another host fails during maintenance?

Assume the site's voting and storage design passed preflight. Suppose `pve04` is drained
and `pve02` fails. The minimum pool follows **4 → 3 → 2 → 3 → 4**.
The first return to three can qualify the interrupted work on `pve04`. Only the return
to four can qualify a new drain.

Record `maintenanceTarget` as `pve04` and `failedHosts` as `["pve02"]` in the host incident.
The [first-return sample](../../engineering/protected-capacity.md) must show `pve04`
excluded from placement. Do not count its vote toward the repaired selection.

1. **Suspend planned work.** Leave `pve04` in a safe state and open an incident under
   each affected service's [restoration plan and SLA](../06-resilience/recovery/README.md#plan-for-every-failure).
   Record the SLA start event. Two hosts provide no assurance of quorum or usable service.
   Check fencing, write authority, data integrity and service health. Keep unsafe writes
   and restarts blocked. Preserve the configured quorum thresholds and separation rules.
2. **Prioritize restoring `pve02`.** Follow the approved recovery path to repair and
   rejoin the failed host. Verify its identity and data catch-up. If recovery changes
   the selected identity, keep the window on hold and reassess the changed selection.
   Record the first failed host to return, even if only one host failed. It must
   be online, caught up and released for placement with quorum, safe writes, fencing
   and working network and storage. Measure that first return, usable service and full
   protection against their own deadlines from the original SLA start event. A first
   repair can meet its deadline while protection remains degraded. Retain each first
   observation and any missed deadline.
   Check [management and rebuild evidence](../../engineering/protected-capacity.md#ceph-management-and-first-return).
   Verify space to rebuild every copy at first safe return with the maintenance
   host still excluded. A healthy snapshot cannot establish uninterrupted service.
3. **Decide whether to resume the same window.** With `pve04` still excluded, verify
   the full set of `N − 1` eligible hosts for a pool that started with `N`. Require
   armed HA, cluster, storage and service quorum, safe writes, separated peers, usable
   endpoints and capacity for the next covered loss. Confirm service health with the
   owner and obtain fresh authority to resume the remaining work. If any check is open, keep
   work suspended and escalate under the recovery plan.
4. **Complete the original task.** Once cleared, resume work on `pve04` only. Follow
   [actions 4–5](#node-maintenance) to return it and verify all `N` hosts and full
   protection before considering another drain. Reconcile the complete pool against
   [fresh inventory and the applied receipt](../../engineering/workload-capacity.md#verify-the-resulting-placement)
   before renewing protection. For discovery, collect again after all hosts return.
   Each new target requires a fresh decision.

<a id="cluster-maintenance"></a>

## When should I disarm the whole cluster?

Use **Disarm HA** for planned cluster-wide work on Corosync or shared networks when
temporary partitions are expected. This suspends automatic fencing and recovery throughout
the cluster. Maintain independent console access for that interval. [1][2]


<a id="reference-when-should-i-disarm-the-whole-cluster"></a>

```mermaid
%%{init: {"theme":"base","fontFamily":"Arial, sans-serif","flowchart":{"nodeSpacing":12,"rankSpacing":18,"padding":8},"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px","lineColor":"#627581","edgeLabelBackground":"#f8fafc"}}}%%
flowchart LR
  Armed["Armed"] -->|Disarm request| Wait["Disarming<br/>Finish active work"]
  Wait --> Released["Disarmed<br/>Watchdogs released"]
  Released -->|Health checks + Arm| Restored["Armed<br/>Protection resumes"]
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef action fill:#fcebdc,stroke:#a16c43,color:#5b3921
  class Armed,Restored control
  class Wait,Released action
```

**Workflow** — *Figure 7. Cluster-wide maintenance suspends protection until re-arming completes.*
The observed state determines when the disarm window starts and ends.
[Arming and resource-mode contract](../../reference/proxmox-ha.md#scheduling-and-maintenance)

The model qualifies observed disarm, completed HA work, watchdog release and independent console access before maintenance, then checks health and armed readback.
[Proxmox HA behavior and planned assessment](../../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml).

[![Qualified cluster HA disarm, maintenance and armed readback path](../../../architecture/generated/resilience/ClusterHaMaintenanceAcceptance.svg)](../../../architecture/generated/resilience/ClusterHaMaintenanceAcceptance.svg)

**Design view.** *Figure. The planned path begins while protection is armed. Start maintenance
after confirmed disarm, completion of active HA work, watchdog release and independent console
access. Request arm after the health checks, then confirm armed protection and resource and local
manager readback. A failed gate keeps its step open.*
In SkyView, open [ProxmoxHaBehavior.sysml](../../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml)
and select **Availability | Qualified HA maintenance path**.

1. Select **Datacenter > HA > Disarm HA** and choose `freeze` to retain resource
   state. Choose `ignore` when the plan requires manual resource movement.
2. Wait for **disarmed** in Status. An active recovery/migration can defer the request.
3. Complete the network/cluster work and restore healthy quorum, storage and connectivity.
4. Select **Arm HA**, wait for the armed state and verify all resource/LRM states.
   Retained node-maintenance flags require their own explicit release.

The native equivalents run in **an authorized Proxmox host shell**. First request disarm
and wait for `disarmed` before beginning the maintenance work.

```bash
ha-manager crm-command disarm-ha freeze
ha-manager status
```

After completing the work and health checks, run in **the Proxmox host shell**.

```bash
ha-manager crm-command arm-ha
ha-manager status
```

<a id="failed-recovery"></a>

## Why is a resource waiting or in error?

1. Read the HA state and failed task log. Check quorum/fencing first, followed by
   every disk, network, eligible host, resource affinity and available memory.
2. If `recovery` has no eligible destination, restore that destination or explicitly
   revise the approved placement policy. Record any reduced separation.
3. For `error`, first establish a single safe guest instance. Set **Request State = disabled**,
   fix the underlying failure, then request **started** and verify application recovery. [3]
4. If guest data is unavailable, follow host/VM restore and reconcile the owning tier's
   original state. [Host recovery](../06-resilience/recovery/host.md)

<a id="undo"></a>

## How do I remove a rule or HA supervision?

1. Update the local HA inputs so the next run matches the intended result.
   Set `state: absent` on a selected rule to remove it. To remove HA membership,
   set `state: absent` on that resource and remove it from retained rule memberships.
2. For an immediate GUI change, remove the resource from affected affinity rules first.
   Remove a whole rule if its remaining membership would be invalid.
3. Select the resource in **HA > Resources > Remove**. The VM remains present and
   its current run state is retained. Future host recovery uses the chosen alternative
   until it is enrolled again. [1][3]
4. Inspect resource/rule lists and record the changed recovery coverage. Verify the
   next HA reconciliation before closing the change. Keep explicit absent entries
   until a successful run, then remove them from local inputs.

## References

Sources 1–7 checked 2026-11-14. The field reference owns exact defaults and API names.

1. [HA manager procedures and native CLI](https://github.com/proxmox/pve-ha-manager/blob/master/src/PVE/CLI/ha_manager.pm).
2. [HA fencing/status implementation](https://github.com/proxmox/pve-ha-manager/blob/master/src/PVE/API2/HA/Status.pm).
3. [Resource retry, state and failback contract](https://github.com/proxmox/pve-ha-manager/blob/master/src/PVE/HA/Resources.pm).
4. [Node-affinity constraints](https://github.com/proxmox/pve-ha-manager/blob/master/src/PVE/HA/Rules/NodeAffinity.pm).
5. [Resource-affinity constraints](https://github.com/proxmox/pve-ha-manager/blob/master/src/PVE/HA/Rules/ResourceAffinity.pm).
6. [CRS controls](https://github.com/proxmox/pve-manager/blob/master/www/manager6/form/CRSOptions.js).
7. [QEMU migration requirements](https://github.com/proxmox/pve-docs/blob/master/qm.adoc#qm_migration).
8. [Proxmox VE HA manager, Node Maintenance](https://github.com/proxmox/pve-docs/blob/master/ha-manager.adoc#ha_manager_node_maintenance).

[2]: https://github.com/proxmox/pve-ha-manager/blob/master/src/PVE/API2/HA/Status.pm
[5]: https://github.com/proxmox/pve-ha-manager/blob/master/src/PVE/HA/Rules/ResourceAffinity.pm
