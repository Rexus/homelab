# Reference

Exact inputs and command contracts. Use the [architecture](../../architecture/README.md),
[deployment](../03-deployment/README.md), [development](../04-development/README.md), or
[administration](../05-operations/README.md) guides for an end-to-end task.

Naming and allocation guides are grouped under [Conventions](../02-conventions/README.md).

| Contract | Reference |
| --- | --- |
| Capability implementation choices, interfaces and recovery context | [Capability references](capabilities/README.md) |
| Supplied workflows, external commissioning and live acceptance boundaries | [Implementation support](implementation-support.md) |
| CLI flags, defaults and manual equivalents | [Repository scripts](repository-scripts.md) |
| Deployment-host tools, Ansible runtimes and prechecks | [Control-node tooling](control-node-tooling.md) |
| Delivery roles mapped to selected Flux, Spinnaker and recovery components | [Tier 1 delivery implementation](tier-1-delivery.md) |
| Selected approval enforcement, product limits and denial tests | [Spinnaker approval implementation](spinnaker-approval.md) |
| Cache input locations, storage/tuning and consumer behavior | [Proxy/cache reference](proxy-cache.md) |
| Synthetic log manifests and reconciliation reports | [Logging evidence checker](logging-evidence.md) |
| Tier 0 receiver inputs, files and limits | [Syslog receiver contract](syslog-receiver.md) |
| Producer trust, forwarding, NAS checkpoints and independent backup | [Logging pipeline](logging-pipeline.md) |
| Tier 0 native CA runtime and production bundle | [OpenXPKI inputs](openxpki.md) |
| HSM signing and wrapping timings | [YubiHSM 2 vendor performance](yubihsm-performance.md) |
| Shared defaults and tier-local overrides | [Platform inputs](platform-inputs.md) |
| Guest network attachment fields | [Network inputs](network-inputs.md) |
| Zone/VNet allocations and actual deployment attachments | [Network plan](../02-conventions/network-plan.md) |
| Approved image references | [Template catalog](template-catalog.md) |
| Template publisher fields, defaults and provider compatibility | [Publication inputs](template-publication.md) |
| VM names, tags and IDs | [Proxmox conventions](../02-conventions/proxmox-conventions.md) |
| VMID allocation groups and uniform guest categories | [VMID convention](../02-conventions/vmid-convention.md) |
| HA menu, affinity and native balancing | [Proxmox HA controls](proxmox-ha.md) |
| Runtime variables | [Environment conventions](environment-variables.md), [example](environment-file-example.md) |
