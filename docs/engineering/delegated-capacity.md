# Delegate capacity for Software Intake

Tier 2 requests the cache guests. Tier 1 requests the publication worker. Each team chooses
its CPU, memory and disk sizes within the capacity available to its project. Tier 0 owns the
policy, approved sources, executor, credentials and access to each tier's state. See the
[authority view](../reference/capabilities/04-hosting/02-provisioning.md#delegated-provisioning)
and the [comparison with Software Intake](shared-platform-review.md).

The [Tier 0 writer](../../tier-0/scripts/delegated-capacity.py) implements the infrastructure
portion of `HL-REQ-PLATFORM-DELEGATION` for `cache` and `intake`. It accepts a complete set
of approved guest slots. It can create VMs and increase capacity. Refuse a partial group,
shrink, deletion, replacement, move, import, added device or unrelated change. A different
population needs a new [accepted selection](protected-capacity.md) and reviewed VM inputs.
A template release, HA enrollment, guest maintenance and incident recovery have their own
writers. The site must qualify each privileged path before enabling self-service.

## Prepare a protected executor

1. Use a Tier 0-controlled Linux workspace with reviewed generated siblings for Tier 0,
   Shared and the consuming tier. Retain the generated prefix. Keep the approved code,
   provider locks, tools, inventory, configuration, policy and state outside requester
   control. Never run caller code, a workload pipeline or a caller's checkout with provider
   credentials. Only the request body crosses the boundary. The trusted launcher fixes the
   action, setup and environment. It supplies a clean home and tool path with all dependencies
   installed. The control-node precheck runs in check mode.
2. Keep the consuming tier's original local backend, default Terraform workspace and exclusive
   writer. Use one protected workspace per environment. Restore its state and latest receipts
   together. Prevent concurrent access through other hosts and direct CLI or CI paths.
   Local file locks cannot exclude an independent copy. Preserve the Tier 0
   [qualified template registry](../operations/01-hosting/templates/template-lifecycle.md)
   under `.terraform/protection/template-baselines.json`.
3. Supply the [guest selection and profiles](guest-handoff.md#approve-the-request) in the
   consuming tier. Each profile's `revision` is the recorded Tier 0 approval hash. Keep the
   original for a retained full clone. Select an active approval for each creation. Match the
   provider endpoint and approved security profile. The selection binds the change ID,
   owner, VMIDs, eligible hosts, protection claim and restoration plan.
4. In the protected copy of `terraform/deployments/<setup>/`, prepare the approved setup
   values as private `terraform.tfvars.json`. Use the same variable names as the
   [cache](../../tier-2/terraform/deployments/cache/terraform.tfvars.example) or
   [intake](../../tier-1/terraform/deployments/intake/terraform.tfvars.example) example.
   Include the complete `vm_instances` map and reviewed `ssh_public_keys`. Keep
   `ssh_public_key_files` empty. Use the reviewed `automation` account with keys and no password. Put any environment-specific VM settings in that JSON.
   The writer uses an explicit variable file and an empty environment file. Shared references,
   common variables and inventory still follow the [deployment wrapper](../../shared/scripts/deploy.sh).
   Exclude other auto-loaded overrides and credentials from the Terraform files.
5. The launcher injects scoped `PROXMOX_API_URL`, `PROXMOX_API_TOKEN_ID` and
   `PROXMOX_API_TOKEN_SECRET` from protected custody. Keep the endpoint and writer identity
   fixed. The requester cannot choose or receive them. No signing material, state, plan,
   token or private input belongs in Git.

## Bind the operation

Run `python3 -I scripts/delegated-capacity.py snapshot --setup cache --environment prod`
from the Tier 0 repository to obtain the protected configuration and base revisions.
Use `--setup intake` for the worker. Review the selection and fingerprint independently.
The configuration digest covers the reviewed files, including the selected tier binding.
The base includes local state and the previous applied receipt. `initial` is for first
creation only. Stop for reconciliation if state is lost, incomplete or in doubt.

The following request shape shows both cache keys. Replace the illustrative sizes,
identities and digest placeholders with approved inputs. Submit the same bytes to both
operations. The SHA-256 includes whitespace and the final newline.

```json
{
  "project": "example-lab",
  "setup": "cache",
  "environment": "prod",
  "requesterIdentity": "example-team",
  "changeId": "example-42",
  "acceptedBaseRevision": "initial",
  "configurationRevision": "<reviewed configuration SHA-256>",
  "securityProfileRevision": "<approved profile revision>",
  "members": {
    "cache-1": {"cores": 4, "memoryMiB": 4096, "disksGiB": {"scsi0": 30, "scsi1": 250}, "baseline": "<approval SHA-256>"},
    "cache-2": {"cores": 4, "memoryMiB": 4096, "disksGiB": {"scsi0": 30, "scsi1": 250}, "baseline": "<approval SHA-256>"}
  }
}
```

For `intake`, use the separate project, identity, revisions and grant. Request just
`intake-1` with its approved boot and workspace interfaces. The writer copies only positive
integer sizes into the protected VM map. All names, devices, access keys, source settings,
network and storage selections come from reviewed inputs.

### Independent Tier 0 decisions

The site's authenticated ingress verifies identity and ownership. Its policy service writes
two separate owner-only JSON files under Tier 0
`.terraform/protection/delegation/<setup>/<environment>/`. Use a private directory with
mode `0700` and regular files with mode `0600` owned by the executor. Protect the entire
path. The caller cannot supply these files or authorize itself. An automated decision can
admit a routine request. No per-guest manual sizing approval is required.

| File | Required fields and source |
| --- | --- |
| `policy.json` | `project`, `setup`, `environment`, `configurationRevision`, `securityProfileRevision`, `requesters` (list of allowed identities), `executionIdentity` (Linux username), `providerUrl`, `providerTokenId`, `attachments` (list of objects with `bridge` and `vlanId`), `datastores` (list of IDs) and `quota`. |
| `decision.json` | `requestSHA256` and `policySHA256` over the exact bytes, `authenticatedRequester`, timezone-aware `validFrom` and `expiresAt`, `availableAfterReserve` and five affirmative Boolean findings. These are `authenticated`, `granted`, `scopePermitted`, `protectedBaselinePolicyRespected` and `writerAuthorized`. |

Both `quota` and `availableAfterReserve` give ceilings for the **whole resulting project**
in `members`, `cores`, `memoryMiB` and `diskGiB` (all requested guest disks).
Deduct other workloads, protected spare capacity and storage overhead before issuing
the decision. The site must measure and reserve resources across writers. The local
comparison cannot establish physical capacity, quotas in other projects or real host health.

## Plan, apply and hand over

The protected launcher invokes these steps separately. Keep the request file private.

```bash
python3 -I scripts/delegated-capacity.py plan --setup cache --environment prod < request.json
```

Review the accepted request, full Terraform plan and provider scope inside Tier 0. Check
the selected VMs, placement, device sizes, static attachment, boot source and authorized
access. A retained guest also needs the previous applied identity and original revision.
The active approval can change independently of that guest. Reconcile any refusal before
issuing a new operation. Only a separately authorized apply may proceed.

```bash
python3 -I scripts/delegated-capacity.py apply --setup cache --environment prod < request.json
```

The writer holds the template lock. Shared locks the tier workspace, checks the default
workspace and repeats the plan comparison. Immediately before apply, the writer rechecks
the decision, expiry, state, source registry, configuration, projection and plan. It marks
the change ID as consumed under `attempts/` before invoking Terraform. Reformatting
the request cannot reopen the same change. The result contains only a request digest and status on success.
Refusal returns a generic status. Keep the private review, authorization records and outcome
together under the operation digest. Treat the saved plan as sensitive.

If an attempt lacks a confirmed outcome, stop. Check actual provider state and the original
backend, reconcile the partial result and reauthorize with a fresh change ID. Never retry
the consumed operation or discard the record to force progress. A successful apply creates
the tier's `applied.json`. Collect [independent guest observations](guest-handoff.md#record-the-observations)
before configuration. Verify [host separation](protected-capacity.md#hand-off-a-protected-group-to-tier-0)
and the cache service separately. The publication worker remains standalone.

The [isolated tests](../../tests/test_delegated_capacity.py) exercise generated repositories
with command doubles. Authentication, real token permissions, external state exclusion,
physical capacity, provider behavior and stakeholder acceptance remain
[site checks](verification.md#baseline-publication-and-delegated-capacity).
