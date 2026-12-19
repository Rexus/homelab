# Verify Foundation before Stage 1

Use the [Foundation ready checklist](../deployment/foundation/README.md#foundation-ready)
for each installation. The operator owns the decision. For the managed Linux path the
[offline check](../../scripts/skyview/check_foundation.py) compares current findings with
Shared's selection and Tier 0's active approval. It reads private files without contacting
the cluster, modifying the registry or granting deployment authority.

## Define the attempt

Before collecting observations, have the owner approve one private `request.json` per
receiving Terraform root and environment. Keep the approved request independent of the
observation files. The example uses a new cache root and an operator-selected observation
window. Replace the illustrative values and the placeholder digest.

```json
{
  "installation": "lab", "attempt": "install-01",
  "root": "tier-2/cache", "environment": "lab",
  "modelRevision": "reviewed-model", "implementationRevision": "reviewed-kit",
  "hostKind": "manual-vm", "executionHost": "boot-1", "workspaceId": "workspace-01",
  "endpoint": "https://pve.example.invalid:8006",
  "route": "offline", "sourceSHA256": "<approved manifest SHA-256>",
  "state": "fresh", "startedAt": "2026-01-02T09:00:00Z", "maxAgeSeconds": 3600
}
```

Record the selected model and implementation revisions, verified workspace filesystem or
storage identity and credential-free API origin. Select `manual-vm` or `existing-linux`.
For `connected`, pin the approved source inventory. For `offline`, pin the approved
bundle manifest. Use lowercase SHA-256 hex digests and timestamps with explicit time zones.
Determine [state custody](#verify-state-custody) before finalizing the request.

## Record the findings

In private `observations.json`, key one current finding by each applicable name below.
The following fragment shows the common fields and the additional field for `workspace`.
Use the SHA-256 of the exact request file bytes, including any final newline. Each
`evidenceSHA256` identifies the retained observation behind that finding.

```json
{
  "workspace": {
    "requestSHA256": "<approved request digest>",
    "operator": "commissioning-operator", "observedAt": "2026-01-02T09:10:00Z",
    "evidenceSHA256": "<mount and access record digest>",
    "result": "passed", "id": "workspace-01"
  }
}
```

Use the latest attempt. Each finding must have `result` equal to `passed`, fall within
`maxAgeSeconds` of the check and be observed at or after `startedAt`. An earlier success
cannot replace missing, failed, stale, skipped or conflicting evidence.

| Finding | Required details and retained evidence |
| --- | --- |
| `protectedAccess`, `hostSecurity` | Separate findings for tested management paths and recorded host security, including exceptions. |
| `identity` | Observed `host` and `kind` match the selected execution host and kind. Include integer `vmid` for the manual VM. |
| `fullClone` | Manual VM only. Distinct integer `sourceVmid` and `guestVmid`, with the latter matching `identity.vmid`. Verify the manual task and backing chain before recording `independentDisk: true`. |
| `tools`, `ssh`, `apiTrust`, `workspace` | Four findings for verified versions, SSH access, verified TLS and scoped API access, and writable accepted storage. Include the observed `endpoint` on `apiTrust` and `id` on `workspace`. |
| `independentAccess` | Check workstation or console access, credentials, DNS, time, tools and retained inputs without the normal execution host or Stage 1 cache. |
| `connected` or `offline` | Use the selected route's key and observed `sourceSHA256`. Test authorized source access or verify bundle integrity and target compatibility. |
| `guestRestore` | Record the source trial's `cloneVmid`, approved `revision` and `bootVerified: true` after restoring the disposable guest. Retain the actual backup and restore record. |

The manual VM's birth revision can differ from the managed Linux source selected for
new guests. Retain the [original Tier 0 qualification JSON](../operations/01-hosting/templates/template-lifecycle.md#how-is-a-managed-linux-revision-qualified)
as `qualification.json`. Its canonical digest must match the active record. The check
uses Tier 0's [registry reader](../../tier-0/scripts/lib/template_baseline.py), compares
the cluster, Shared default VMID and published consumer fields, and matches the observed
artifact and trial. A retained historical approval alone cannot qualify new clones.

## Verify state custody

The guest restore establishes that a VM can boot. Separately prove which state may control
the target resources. For either path include a `writer` finding with `authorizedHosts`
containing only the selected execution host and `otherWritersExcluded: true`. Verify
exclusive access before recording this result. Keep jobs disabled during recovery.

- **Existing root.** Set `state` to `existing`. Put `expectedState` in the approved request
  with the original `lineage`, nonnegative integer `serial` and `bindingsSHA256` of the
  accepted resource address to provider identity mapping. Use the same export format
  for both observations. Record the independently recovered values under
  `originalStateRecovery.restored`. All three must match. Omit absence claims.
- **Fresh root.** Set `state` to `fresh`. Supply two independently retained findings,
  `backendAbsent` and `inventoryAbsent`, each with integer `matches` equal to zero.
  Check the authoritative backend and the target resource inventory. Rehearse a disposable
  state restore in isolation. Record `custodyRehearsal` with `isolated: true` and matching
  `original` and `restored` objects using the three fields above. Omit `expectedState`
  and `originalStateRecovery`. Protect real state immediately after its first write.

Unknown history or missing original state withholds handoff. Follow
[Bootstrap recovery](../operations/06-resilience/recovery/bootstrap.md) to fence the old
writer, identify the authoritative copy and recover control. Time return of control and
renewed independent recoverability separately under the applicable SLA.

## Check the decision

Run from the upstream Linux checkout with the existing model binding environment
(`python-hcl2==8.2.0`). Set `private` to the protected attempt directory, `shared`
to the owning Shared repository and `tier0` to the corresponding Tier 0 repository.

```bash
python3 scripts/skyview/check_foundation.py \
  --request "$private/request.json" --observations "$private/observations.json" \
  --catalog "$shared/templates/proxmox-catalog.tfvars" \
  --registry "$tier0/.terraform/protection/template-baselines.json" \
  --trial "$private/qualification.json"
```

Require exit zero and `status` equal to `ready`. Retain the JSON with its input hashes,
scope, VMID, revision and image digest. An unsuccessful exit, including `withheld`,
stops the handoff. Resolve the cause and review the current inputs again. Compare every
effective per-VM override at [Stage 1 clone selection](../deployment/stage-01-software-intake/README.md#cache-full-clone-deployment).

The check compares records supplied by authorized owners. The operator must establish
their provenance, the underlying observations and the absence of newer conflicting
results. Hashes alone cannot authenticate a record or prove a restore. Keep all private
inputs and results outside source control. The [isolated cases](../../tests/test_foundation_handoff.py)
exercise the supported routes and refusals. Record [owner validation](verification.md#stakeholder-validation)
separately after the recovery walkthrough.
