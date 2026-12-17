# Verify a guest before configuration

The [Shared Platform handoff](implementation-binding.md#platform-guest-handoff) applies to each
`cache` VM in Tier 2 and to `intake-1` in Tier 1. Terraform creates infrastructure. The operator
compares each resulting VM with its request before Ansible may configure it. A mismatch holds
the whole selected play, including SSH known-host resets. The tier retains the VMs and state.

## Approve the request

Add these fields to the tier's private [capacity selection](protected-capacity.md#select-the-service-and-restoration-plan).
The example shows the cache pair. Use actual decisions and identities. The sample deliberately
withholds approval. The service owner supplies the change ID. Tier 0 qualifies the template,
boot policy, storage, network and destinations. Record permission for the change separately from
profile acceptance and provider readiness. The owner selects the maximum evidence age in seconds.

```json
{
  "guestRequest": {
    "changeId": "example-change-1", "ownerTier": 2,
    "permitted": false, "profileAccepted": false, "providersReady": false,
    "maxObservationAgeSeconds": 120
  },
  "guestProfiles": {
    "linux": {
      "templateVmid": 9101, "templateNode": "node-a", "templateTitle": "rocky-template-build-1",
      "revision": "published-revision-1", "secureBoot": true,
      "bios": "ovmf", "machine": "q35", "scsiHardware": "virtio-scsi-single",
      "preEnrolledKeys": true, "tpmVersion": "v2.0"
    }
  },
  "memberProfiles": {"cache-1": "linux", "cache-2": "linux"}
}
```

For `intake`, use `ownerTier` 1 and `"memberProfiles": {"intake-1": "linux"}` with that change's
approved profile. Each key references one profile. Use the same profile for equivalent guests.
A replacement template requires its own approved revision. Keep the original creation record
for retained guests. Check the original source and boot devices against prior state even
when a later catalog entry reuses the VMID or the old entry has been removed. The current
catalog is required at creation. The [delegated writer](delegated-capacity.md) also checks
the active approval for each creation and the previous applied revision for each retained VM.
Tie `revision` to an independently retained build or release record and verify the actual copy
against it. Withhold configuration if this evidence is missing.

If the checker reports `guest-receipt-profile-mismatch`, hold the play. Compare the receipt
with the protected per-key approval, original plan and provider record. Never rewrite a
receipt or accept a later catalog entry to clear a mismatch. For an observation error,
collect fresh evidence and [retry configuration](#provision-and-inspect) against the original
apply. For an untrusted receipt or a different resource, reconcile under the original writer
before proceeding. See the [isolated examples](verification.md#from-a-request-to-service-checks).

Use explicit boot hardware. Match the VM's firmware and policy, including whether Secure Boot
must actually be active. Pre-enrolled keys alone cannot prove its state. Set `tpmVersion` to
`null` for an approved profile without a TPM. This check covers the selected boot hardware
and guest state. Encryption and later volume enrollment require their own checks.

## Provision and inspect

1. From the owning tier, [review the plan](protected-capacity.md#review-a-guest-plan). Inspect the
   resolved `members[].guest` entries. The [plan comparison](../../shared/scripts/guest_plan.py)
   checks both planned values and resource changes against the approved profile, effective network
   and disk inputs. A provider-assigned MAC may be unknown until creation.
2. Apply the approved plan with `--terraform-only`. Keep `applied.json` in the same private
   `.terraform/protection/<setup>/<environment>/` directory as `selection.json`. This is the
   earliest time to collect observations for this apply. Retain the successful apply record,
   original state identity and protected source records separately.
3. Obtain fresh read-only observations from the actual provider and independently from each
   booted guest. Use a trusted console or approved management channel. Do not initialize a data
   disk or alter the VM to make the check pass. Record [the two samples](#record-the-observations)
   in a private `guests.json` beside `applied.json`.
4. Run `bash scripts/deploy.sh cache --ansible-only` or `bash scripts/deploy.sh intake --ansible-only`
   in the same tier and environment with the reviewed inventory and variables. The
   [handoff checker](../../shared/scripts/check_guest_handoff.py) checks both samples and
   [resolves Ansible targets](../../shared/scripts/guest_targets.py) with the effective extra vars.
   On success it records `handoff.json` before configuration starts. Keep this release and the
   separate Ansible result. Service checks, HA enrollment and SLA qualification follow later.

The controller needs `flock`, `ansible-inventory` and the same decryption inputs as the play.
The wrapper serializes operations in this local setup directory. Coordinate any other writers
separately. This path supports the repository's static IPv4 inventory formula or a matching
literal address, with the selected deployment group and standard SSH transport. Check the trusted
controller, SSH configuration, host identities, secrets, plugins and permissions separately.
Never accept a host key on the strength of a plan alone.

## Record the observations

Use [the executable sample builder](../../tests/capacity_fixture.py) for the JSON shape and
[the refusal cases](../../tests/test_guest_handoff.py) for negative examples. These are synthetic
test inputs. Never manufacture site evidence from a plan. The checker reads normalized records
and evaluates them offline. The operator remains responsible for authenticating both sources,
their completeness, the approved scopes and the collection times.

Include these top-level fields in `guests.json`.

| Field | Meaning |
| --- | --- |
| `setup`, `environment`, `ownerTier`, `changeId` | Exact approved request and owning tier |
| `planSHA256`, `bindingSHA256`, `appliedAt` | Reviewed binary digest, selection digest and matching successful apply time |
| `appliedSHA256` | Lowercase SHA-256 of the exact bytes of `applied.json`, including its final newline |
| `proxmox`, `guests` | Separate arrays. Each contains one row per selected key, even when two VMs share a profile |

Every row needs `inventoryName`, integer `vmid`, `changeId` and offset-qualified `observedAt`.
Correlate the provider ID to the actual guest through the trusted collection path and MAC.
Use the oldest reading represented by each row. Reject missing, duplicate, stale and mixed-change
records. The checker compares the two arrays by identity, independent of order.

### Provider row

Inspect the running VM, storage provider, clone record and physical asset inventory.
The following example illustrates one synthetic cache VM.

```json
{
  "inventoryName": "cache-1", "vmid": 2411, "changeId": "example-change-1",
  "observedAt": "2026-01-01T10:01:14Z",
  "type": "qemu", "name": "site-cache-1", "status": "running", "template": false,
  "node": "node-a", "physicalHostId": "asset-a", "agentEnabled": true,
  "clone": {
    "templateVmid": 9101, "templateNode": "node-a", "templateTitle": "rocky-template-build-1",
    "revision": "published-revision-1", "full": true, "sourceVolumeId": "vm-9101-disk-0"
  },
  "network": {"net0": "virtio=02:00:00:00:00:01,bridge=vmbr0,tag=22,firewall=1"},
  "ipconfig0": "ip=192.0.2.11/24,gw=192.0.2.1",
  "disks": {
    "scsi0": {"datastore": "local", "sizeGiB": 30, "volumeId": "vm-2411-disk-0", "backingVolumeId": null},
    "scsi1": {"datastore": "local", "sizeGiB": 250, "volumeId": "vm-2411-disk-1", "backingVolumeId": null}
  },
  "initializationDatastore": "local",
  "firmware": {
    "bios": "ovmf", "machine": "q35", "scsiHardware": "virtio-scsi-single",
    "efi": {"datastore": "local", "type": "4m", "preEnrolledKeys": true},
    "tpm": {"datastore": "local", "version": "v2.0"}
  },
  "tpmStateId": "vm-2411-tpm", "tpmCreatedForVmid": 2411
}
```

Use unambiguous volume identities across all selected guests and storage providers.
Only record `backingVolumeId: null` after verifying independence. Include every attached
boot and data disk. Inspect initialization storage separately. Confirm TPM creation provenance
before recording the VMID for which the state was created. With no TPM, set `firmware.tpm`,
`tpmStateId` and `tpmCreatedForVmid` to `null`. For legacy BIOS set `firmware.efi` to `null`.

### Guest row

Read the actual hostname, interfaces, addresses, default route, block devices, boot state,
TPM and running agent. Map disks to controller slots. Use whole-device capacity in GiB.
The filesystem and mount may still be absent at this point.

```json
{
  "inventoryName": "cache-1", "vmid": 2411, "changeId": "example-change-1",
  "observedAt": "2026-01-01T10:01:16Z", "hostname": "site-cache-1",
  "device": "ens18", "mac": "02:00:00:00:00:01", "ipv4": ["192.0.2.11/24"],
  "defaultRoutes": [{"dev": "ens18", "gateway": "192.0.2.1"}],
  "bootDisk": "scsi0", "diskSizesGiB": {"scsi0": 30, "scsi1": 250},
  "bootMode": "uefi", "secureBoot": true, "tpmVersion": "v2.0", "agentRunning": true
}
```

For legacy BIOS use `bootMode: "bios"`. For an approved TPM-free guest use `tpmVersion: null`.
Include all IPv4 addresses of the selected NIC. During reconfiguration only one cache may
already hold the approved VIP. A new pair need not have an owner yet. After installation
[verify the service](software-intake-readback.md) independently.

## Resume after a hold

- If the full wrapper applied infrastructure but found no fresh evidence, it stops before
  configuration. Preserve the receipt and state. With a saved plan, rerun the identical
  `--plan-file` command after recording observations. Its applied checkpoint resumes configuration.
  After direct apply or `--terraform-only`, use `--ansible-only` with the original inputs.
- After configuration was released, collect both observations again after the previous
  `releasedAt`. The wrapper keeps `previous-handoff.json` for this check. A failed
  configuration can already have changed the guest.
- On a mismatch, confirm the owning state, actual placement and any independent maintenance
  or movement. Reconcile under change approval. Never weaken a profile or recreate a guest
  merely to pass a check. A changed plan or selection needs a new review.
- For older deployments without a current receipt, retain the original state and creation
  history. Review a new plan against that state. Establish a receipt through the approved
  Terraform-only path, including a reviewed no-op when appropriate. Stop on unresolved
  changes, missing provenance or proposed replacement. Maintenance remains a separate scope.
