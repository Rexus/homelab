# Step 1b: Proxmox cluster HA

Prepare the cluster and qualify its recovery paths before enrolling guests in Proxmox HA.
For every service that claims redundancy or high availability on Proxmox VMs, Tier 0 must
[keep the members on separate physical hosts](#separate-redundant-vms). Once the failed
host is fenced, an eligible survivor can perform a cold restart of the original guest.
Check the service's interruption and data-loss targets separately.

<a id="figure-cluster-ha"></a>

![Planned migration, HA restart and application failover](../../../reference/diagrams/availability-cases.svg)

**Workflow:** *Figure 1. Live migration needs a healthy source. Host-loss HA establishes safe
ownership before a fresh boot. Application-level failover uses a running replica.* Only source
and survivor hosts are drawn. The surrounding cluster supplies quorum, usable disks and recovery
capacity. Qualify the selected recovery path before enrolling important guests.
[Availability and scaling design](../../../reference/capabilities/04-hosting/05-availability.md)

**Working repository:** `<prefix>-tier-0/` on the approved execution host.
Host cluster membership, live storage and fencing are foundation prerequisites. The supplied
HA playbook manages guest enrollment and affinity. It does not create the host cluster.

<a id="proxmox-cluster-and-ha"></a>

**Branch from** [Foundation Step 1](../README.md#step-1-prepare-hosts-and-networks).
Complete actions 1-2 before adding guests, continue with guest SDN activation,
then resume actions 3-6 from Foundation Step 10 after a disposable clone exists.
[Host options and return](README.md#step-5-select-optional-branches-before-adding-guests)

Use **Proxmox VE 9+** affinity rules. The 9.2+ native HA scheduler balances
HA-managed resources only. Check installed-release help for dynamic balancing,
automatic rebalancing and arm/disarm controls.
[HA field reference](../../../reference/proxmox-ha.md)

## Contents

1. [Prepare and join hosts](#prepare-and-join-hosts)
2. [Qualify mobility and failure capacity](#make-guests-movable)
3. [Set initial guest placement](#terraform-against-the-cluster)
4. [Initialize and select HA policy](#enable-ha)
   - [Separate redundant VMs](#separate-redundant-vms)
5. [Apply policy and select scheduling](#select-rebalancing)
6. [Prove service recovery](#prove-failover)

<a id="prepare-and-join-hosts"></a>

## 1. Prepare and join hosts

Use installed hosts with their final names, working DNS/time and independent consoles.
An accepted existing cluster proceeds directly to the membership checks. [1]

1. Select compatible Proxmox releases. On every switched cluster member, prepare
   [both Corosync interfaces](network.md#host-side-vlans) on distinct subnets.
   Configure Corosync 1 on `vmbr0.20` through `bond0` and Corosync 2 on `vmbr1.23`
   through `bond1`. Use both addresses when creating or joining the cluster.
2. On the first host, use **Datacenter > Cluster > Create Cluster**.
3. Use its **Join Information** and **Join Cluster** on each empty joining host.
   Joining replaces that host's cluster configuration. Preserve existing guests before joining.

Run in **an authorized Proxmox host shell**.

```bash
pvecm status
pvecm nodes
```

**Expected result** is the intended host membership with working quorum.
On new and existing switched clusters, also compare each member's configured
Corosync addresses and link status with the host record. Confirm peer reachability
over both paths under the expected storage and migration load. Both links must
be available even if only one carries traffic. Record any missing link as
degraded protection and withhold the redundancy claim.

Three independent hosts are the ordinary HA minimum. A two-host/QDevice design requires
its own tested failure model and an independent witness. [1]

For the four-host Ceph design, have Tier 0 commission Ceph after the hosts join.
[Verify the commissioned Ceph cluster](README.md#verify-the-commissioned-ceph-cluster)
before counting its pool as shared storage. Proxmox and Ceph have separate quorums.

For [planned maintenance with HA](../../../reference/capabilities/04-hosting/05-availability.md#planned-host-maintenance),
record at least four eligible hosts and the actual vote distribution. Check quorum with
each host offline and after each possible additional loss. Four ordinary votes alone
leave only two of the required three after both absences. Withhold maintenance approval
until the selected voting arrangement passes. [1]

<a id="make-guests-movable"></a>

## 2. Qualify mobility and failure capacity

Check **every eligible destination host** before enrolling a guest.

| Check | Required result |
| --- | --- |
| Every disk | OS, data, EFI, TPM and cloud-init volumes accessible on the recovery target |
| Storage path | Resilient shared storage, or supported replication with a tested recovery-point policy |
| Network | Matching bridge/VNet availability, VLAN/MTU and permitted migration/service paths |
| CPU and hardware | Compatible guest CPU model, qualified passthrough/devices and accessible media |
| Cluster ownership | Quorum and tested watchdog/fencing |
| Remaining capacity | Required guests fit after the selected host loss, including host/Ceph reservations |

**Corosync redundancy qualification plan.** Reserve the following cases for a
separately authorized isolated exercise with independent consoles and an
approved SLA restoration plan. Plan one whole bond loss at a time for each
host. Record membership, votes and peer traffic on the surviving path before,
during and after each case.

| Unavailable bond | Required surviving path | Acceptance |
| --- | --- | --- |
| `bond0` | Corosync 2 on `vmbr1.23` through `bond1` | All members remain connected with quorum |
| `bond1` | Corosync 1 on `vmbr0.20` through `bond0` | All members remain connected with quorum |

After each case, Tier 0 must restore both links within the agreed SLA and
recheck peer reachability, membership and quorum before proceeding. Record
service continuity and time to restore redundant protection separately. These checks
cover a single bond loss. Qualify shared switches, management, guest networks
and Ceph availability separately.

A spare host provides capacity. Shared/replicated storage provides accessible disk state.
Application replicas provide their native continuity protocol. Select and test the needed
combination. Replicated local storage can lose writes since its last completed synchronization. [2][3]

For the maintenance option, repeat the checks with each proposed drain excluded. Confirm
that all displaced guests fit together and the remaining hosts can still handle a failure.
Recheck the [one-host maintenance conditions](../../../operations/01-hosting/proxmox-ha.md#node-maintenance)
against live placement before every window.

For the selected shared-storage path, verify the **whole guest**, including additional disks.
Use the [effective datastore for each disk](../../../reference/platform-inputs.md#vm-disk-storage).
Even with `scsi0` on `vm-data`, a local `scsi1` or host device can restrict recovery destinations.
Qualify each path on every eligible host.

**Before guests exist**, return to the host setup page, complete SDN activation
and Foundation storage/firewall checks. Resume below from Foundation Step 10.
[Return to host options](README.md#step-5-select-optional-branches-before-adding-guests)

<a id="terraform-against-the-cluster"></a>

## 3. Set initial guest placement

Edit the **owning tier's original Terraform inputs**. Preserve its resource identities and state.

| File / field | Set |
| --- | --- |
| Shared `config/platform.tfvars`, `default_platform_node_name` | Default initial destination node |
| Tier `terraform/deployments/<setup>/terraform.tfvars`, `vm_instances.<key>.proxmox_node_name` | Distinct initial hosts for the selected Linux replica set |
| Kubernetes `terraform/deployments/kubernetes/terraform.tfvars`, `nodes.<key>.node_name` | Distinct initial physical hosts for that cluster's control-plane voters |
| Shared `templates/proxmox-catalog.tfvars`, selected template `node_name` | Actual source-template host for cross-node cloning |
| Shared storage classes and tier network inputs | Real datastores and attachments usable on eligible hosts |

Run the selected guest deployment through its own guide, then enroll its existing VMIDs below.
Terraform's initial placement and Proxmox's continuing affinity policy serve successive lifecycle
steps. The QEMU VM modules accept Proxmox-owned relocation after creation. Review the owning tier's
preview after moves. The LXC provider has a separate node-specific behavior contract. [4][5]

Reuse the verified API endpoint. Keep an accepted alternate access path for host failure and
preserve source-template metadata when moving a template.
[API trust and permissions](api-access.md#tls-gate) ·
[Consumer template catalog](../../../reference/template-catalog.md)

<a id="enable-ha"></a>

## 4. Initialize and select HA policy

Run from **`<prefix>-tier-0/`**.

```bash
bash scripts/init-local-files.sh --setup proxmox-ha
```

Edit **Tier 0 `ansible/group_vars/proxmox_ha.yml`** using the supplied example.
Set `proxmox_ha_resources` to the existing selected guests and `proxmox_ha_rules` to their
placement rules. Select exact Proxmox guest names, or use `vmid` for unambiguous IDs.
Start qualification with a disposable VM.
[Input structure](../../../../tier-0/ansible/group_vars/proxmox_ha.yml.example)

### Separate redundant VMs

Platform owns the placement policy for **every Proxmox VM group claiming redundancy or HA**.
The consuming service supplies the complete protection group with stable guest keys and
current VMIDs. Tier 0 verifies the mapping from node names to physical servers, qualifies
eligible hosts and enforces **Keep Separate** for the group. A single VM has no peer to
separate and cannot support a redundancy or HA claim for that service.

1. Before creation, agree the eligible hosts with Tier 0 and check the
   [initial placement](#terraform-against-the-cluster) in the owning tier's plan. Each
   member needs a distinct physical server. Two node aliases for one server count once.
2. After creation, Tier 0 enrolls every VMID in the group and applies one enabled
   [negative resource-affinity rule](https://github.com/proxmox/pve-docs/blob/master/ha-manager.adoc#L768-L783).
   This rule is mandatory and takes no `strict` field. Keep unrelated groups separate.
   For example, each Kubernetes cluster has its own control-plane voter group.
3. [Apply and verify](#select-rebalancing) under Tier 0 change approval. Check quorum,
   fencing and the active controller. Compare the effective rule and enrolled VMIDs with
   the complete group. Match each controller assignment to the running VM and its physical
   server. Repeat after moves, restarts, replacements and membership changes. Withhold
   acceptance for missing members, conflicting rules or peers on the same host.

The two maps start empty. Merge approved groups into the existing maps. Preserve the
other groups and check [all required disks and networks](#make-guests-movable).
Before running the role, add the
[reviewed membership and separate Tier 0 approval](../../../engineering/protected-capacity.md#hand-off-a-protected-group-to-tier-0)
for every enabled negative rule. Each group must match its owner's receipt.
The role checks actual placement before writing. Verify the effective result afterwards.
See the [consumer handoff example](../../stage-01-software-intake/README.md#cache-host-separation)
for the two maps.

Different groups can share a host. A single failure can therefore remove members from
several groups at once. Check [all affected pairs together](../../../engineering/implementation-binding.md#verify-multiple-protected-pairs)
before counting the same spare resources toward more than one restart.

Keep the rule active after a loss. If no eligible independent destination remains, leave
the member pending and follow the [service restoration plan](../../../operations/06-resilience/recovery/README.md#plan-for-every-failure).
Three separated VMs on three hosts leave one waiting after a host loss. To recover all three
before repair, provide a fourth eligible host with capacity and disk and network access.
Check surviving service, safe restart and restored protection separately.
[Illustrated rule effects](../../../operations/01-hosting/proxmox-ha.md#resource-affinity)

<a id="select-rebalancing"></a>

## 5. Apply policy and select scheduling

The local selections are ready. Run the HA playbook from operations action 3 and complete
its action 4 verification.
Then return here for the disposable-guest failure qualification in action 6.
[Apply and verify HA policy](../../../operations/01-hosting/proxmox-ha.md#apply-ha-policy)

After mobility tests, select the planned-host shutdown policy in **Datacenter > Options >
HA Settings**. On 9.2+, qualify native CRS automatic balancing for the same resource set.
Retain defaults initially and inspect actual resulting moves. ProxLB is a separately selected
alternative scheduler for its own reviewed scope.
[Scheduling procedure](../../../operations/01-hosting/proxmox-ha.md#scheduling) ·
[Exact scheduler fields](../../../reference/proxmox-ha.md#scheduling-and-maintenance) ·
[ProxLB option](step-10b-proxlb.md)

<a id="prove-failover"></a>

## 6. Prove service recovery

1. Test live migration of a disposable guest and verify service/data access on the destination.
2. Use the reviewed fencing/host-failure test with independent console access.
3. Measure the interruption through boot and application recovery. Verify exactly one
   running original guest, intact data, expected placement and healthy surviving services.
4. Test the intended degraded condition, including a pending hard-separated replica.
5. Record the accepted outage/recovery-point result and remaining failure capacity.

Use the [worked failure example](failover.md) for the checks and evidence to retain. Live migration and
host-loss restart exercise different paths in Figure 1.
[Failure and recovery test](failover.md#verify-the-result)

Return to **Foundation Step 10** to complete the selected option's readiness record.
[Foundation return](../README.md#step-10-qualify-selected-ha-and-balancing)

## References

Official sources checked 2026-11-14. Use documentation matching the installed release.

1. [Cluster membership, quorum and QDevice](https://github.com/proxmox/pve-docs/blob/master/pvecm.adoc).
2. [HA fencing, recovery and scheduling](https://github.com/proxmox/pve-docs/blob/master/ha-manager.adoc).
3. [Local storage replication and recovery-point limits](https://github.com/proxmox/pve-docs/blob/master/pvesr.adoc).
4. [Provider multi-node guide](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/guides/multi-node).
5. [Provider container read implementation](https://github.com/bpg/terraform-provider-proxmox/blob/v0.112.0/proxmoxtf/resource/container/container.go).
