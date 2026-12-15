# Recovery procedures

Restore on isolated clean targets with independently held credentials and known-good recovery IDs.
The [tier recovery order](../README.md) owns incident sequencing and evidence preservation;
the [backup policy](../backups/virtual-machines.md#backup-policy) owns custody and RPO/RTO.
Every failure needs [a restoration plan and an SLA](#plan-for-every-failure). Keep the
operating record for each service with its owner. A procedure alone cannot establish recovery.
Choose the [VM, bootstrap, host or whole-platform scenario](../README.md#find-a-task) first;
the procedures below recover the selected service identity and data within that sequence.
Follow each selected runbook in order: preparation establishes the isolated target,
credentials and explicit approval variables used by its later restore/validation tasks.
Do not enter midway using variables retained from another incident or production shell.

## Plan for every failure

Before accepting a failure scenario, list each affected service, including consumers of a
failed shared dependency. Give each service a plan even when failover is automatic or the
deployment has only one instance. Reuse an existing procedure across services when the same
steps apply. Link the applicable SLA and procedure revisions from each record.

| Record for each service and failure | What the owner checks |
| --- | --- |
| Scope and owner | Name the failed unit, service, affected consumers, response owner, authorized recovery operator and escalation contact. Identify the selected deployment revision and normal protection level. |
| Clock and targets | Take the start event and elapsed limits from the approved service level agreement (SLA). State what starts the clock, who timestamps it and what proves each outcome. Apply a single full-restoration deadline to both milestones when that is what the SLA specifies. Never infer a repair deadline from a service-only objective. |
| Safe operation | Identify the surviving path, capacity, quorum and safe writer. List what must stop when a dependency, authority or integrity check fails. Preserve evidence and independent access to approved inputs. |
| Service return | Link the authorized recovery steps. Record the first successful consumer transaction and the relevant refusal check. Count continuous service as zero interruption only with evidence across the event. |
| Protection restored | Repair or replace the failed unit. Verify state, rejoin, placement, membership and the original failure margin. For standalone service, verify the restored single instance and its ability to recover again. |
| Decision | Keep start and completion times, probe results, configuration and evidence revisions. Compare each elapsed time with its own limit. Escalate an expected or actual miss. Record a late recovery as a miss, even if the incident is now resolved. |

Use the same clock origin for the two elapsed times in the
[native restoration assessment](../../../../architecture/model/resilience/HomelabRecoveryRequirements.sysml).
Keep data loss limits with the backup and service owners. Missing coverage, approved targets
or evidence leaves that case open. Record newly discovered failure modes before claiming coverage.
These are the initial paths for the selected designs. The site owner still needs to supply
the applicable SLA records, accepted probes and measured results.

| Failure | Restore the service | Restore the selected protection |
| --- | --- | --- |
| One cache VM, standalone | Follow [cache recovery](../../02-software-intake/README.md#how-is-a-cache-recovered) to restore the sole guest, the same VIP and permitted retrieval. Expect an outage. | Check the disk, service policy and rebuild inputs. No peer transfer is available. |
| One cache VM, redundant | Check the surviving owner or takeover at the same VIP, cold retrieval and refusals. Keep direct WAN bypass denied. | Rebuild the failed guest, check each peer and its independent disk and requalify the selected [member set](../../../engineering/software-intake-readback.md). |
| One VM in another service | Use [VM recovery](virtual-machines.md) and the service procedure below. Preserve original identities and accepted state. For a redundant selection verify continuity through survivors before repair. | Reconcile the owning tier, restore state and validate service-specific eligibility for another failure. |
| One host in the three-host cluster | Follow [host recovery](host.md) and recheck all affected services. Two remaining hosts are below the HA minimum. Two surviving voters out of three can maintain majority but cannot lose another voter. | Restore independent capacity, rejoin and catch up. Check writer safety, quorum, storage and placement before reinstating HA. |

The [verification cases](../../../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml)
separate plan coverage, VM loss and host loss. Test disruptive paths only under separate authorization.

## Recovery procedures by task

| Task | Procedure |
| --- | --- |
| Run a checksum-bound native platform recovery plan | [Automated recovery contract](platform-recovery-contract.md) |
| Extract encrypted control copies | [Clean file extraction](files.md) |
| Verify storage custody and provider recovery | [Existing storage contract](../../../03-deployment/foundation/storage/README.md#recovery-and-existing-installations) |
| Transport original ignored provisioning inputs | [Input custody](input-custody.md) |
| Authorize scheduled Vault snapshots | [Snapshot authentication](vault-backup-auth.md) |
| Recover original inputs/state and Kubernetes state | [Original state and etcd](original-state-etcd.md) |
| Bind an accepted Linux VM restored with a new VMID | [Terraform VM adoption](terraform-import.md) |

<a id="service-data-and-identities"></a>

## Service data and identities

| Task | Procedure |
| --- | --- |
| Restore Vault Raft state | [Vault](vault.md) |
| Restore PostgreSQL from a completed NAS file set | [NAS-file CNPG recovery](cnpg-files.md) |
| Restore CNPG PostgreSQL from object/WAL backups | [Barman recovery](cnpg.md) |
| Restore NetBox database and media together | [NetBox](netbox.md) |
| Restore identity federation | [Keycloak](keycloak.md) |
| Restore FreeIPA and preserve CA identity | [FreeIPA and CA](freeipa-ca.md) |
| Restore shared product data | [Tier 1 products](tier-1-products.md) |

Install scheduled snapshot/copy transport through
[control application backups](../backups/control-applications.md). An empty application installer,
database readiness, replica count, successful snapshot command or restic check is not a product restore.
