# Check Stage 1 cache clones, networking and host separation

Use the [offline checker](../../scripts/skyview/check_cache_readback.py) before change review
and again after an independently authorized installation. It compares the
[modeled cache pair](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
with selected inputs, a saved plan and current observations. It never connects to a site.

- [Capture and check the plan](#capture-and-check-the-plan)
- [Record current observations](#record-current-observations)
- [Compare after installation](#compare-after-installation)
- [Interpret the result](#interpret-the-result)

## Capture and check the plan

Use the initialized **base** Tier 2 cache deployment with static IPv4 guests and one keepalived VIP.
This check excludes environment overlays, DHCP, containers and alternative proxy designs.
Use Linux, the [pinned native tools](publication.md), the guest binding Python environment
(`python-hcl2==8.2.0`, PyYAML and Jinja2), jq and the same Terraform installation as the plan.

The checker reads Shared's `config/platform.tfvars` and
[template catalog](../reference/template-catalog.md#how-consumers-use-it)
(`templates/proxmox-catalog.tfvars`), then applies Tier 2 common and cache overrides.
Each member's `template_vm_id` takes precedence over
`default_linux_vm_template_id`. Each selected VMID needs a Linux catalog entry with
`tpm_state_present = false` for a fresh guest TPM. The kit examples defer template selection.
`full_clone` defaults to true. Both cache defaults and member inputs reject false.

Start from an existing [private saved plan](../reference/repository-scripts.md) for
[Stage 1](../deployment/stage-01-software-intake/README.md).
Keep this network and disk review alongside [the deployment check](protected-capacity.md).
The two records have different digest scopes. This checker hashes the filtered plan and cache
binding. The deployment check hashes the saved binary and the private capacity selection.
Keep them paired by the same reviewed change and retain each checker’s own digest references.
Capture it **before apply**. The deployment wrapper consumes the saved binary after success.
From the upstream checkout, adjust the collection and plan paths for the reviewed deployment.
Use Bash for the commands below.

```bash
TIER2=$(realpath ../homelab-iac/homelab-tier-2)
SHARED=$(realpath ../homelab-iac/homelab-shared)
PLAN="$TIER2/.terraform/plans/review.tfplan"
EVIDENCE=$(mktemp -d "$TIER2/.terraform/plans/cache-review.XXXXXXXX")
(
  set -euo pipefail
  umask 077
  : "${EVIDENCE:?missing private review directory}"
  TF_DATA_DIR="$TIER2/.terraform/data/cache/prod" \
    terraform -chdir="$TIER2/terraform/deployments/cache" show -json "$PLAN" |
    jq -e -f scripts/skyview/cache_plan.jq > "$EVIDENCE/cache-plan.json"
)
```

Stop on an error. The [filter](../../scripts/skyview/cache_plan.jq) retains selected fields from the
[Terraform plan format](https://developer.hashicorp.com/terraform/internals/json-format), including
the final resource tree, clone inputs, actions and unknown markers. From the previous values
it keeps only VMID, name, template flag, clone source and clone mode. Rerun the filter on the
saved plan if an older extract lacks these fields. It excludes user accounts, SSH keys, the
full prior state and unrelated variables. The output still identifies private machines and networks.
Keep all evidence, including the original plan review, under site access controls and outside Git.

```bash
selection=()
# For a reviewed alternative, use one of these instead of the default pair.
# selection=(--cache-mode single --cache-keys cache-1)
# selection=(--cache-keys cache-1 cache-2 cache-3)
cache_check=(python3 scripts/skyview/check_cache_readback.py
  "${selection[@]}"
  --tier-root "$TIER2" --shared-inputs "$SHARED/config/platform.tfvars"
  --terraform-plan "$EVIDENCE/cache-plan.json")
"${cache_check[@]}" > "$EVIDENCE/review.json" && cat "$EVIDENCE/review.json"
```

Without selection arguments the check expects the named redundant pair from the native
reference. For another approved deployment, take the keys from its independent design
review. Never derive the expected set from the plan being tested. The count follows
the distinct keys. Redundancy is the default and needs at least two. Single mode needs
exactly one. Keep the same arguments for observations. A selection change requires new
evidence. The reference diagram continues to describe the pair.

Require exit zero with `binding` and `plan` passed. The [source check](../../scripts/skyview/check_edge_disk_binding.py)
evaluates the selected network key against the native reference and provider. It resolves the tier
and Shared inputs, Ansible targets, VM names and listener. Compare all final
`module.vms["…"].proxmox_virtual_environment_vm.this` resources, including unchanged VMs, with
the [root](../../tier-2/terraform/deployments/cache/main.tf) and
[VM module](../../tier-2/terraform/modules/vm/main.tf). Expect `edge` and no guest VLAN tag
for both starter NICs. The default uses explicit addressing. Optional lookup needs its resolved
`module.environment.data.external.sdn_network` subnet and gateway in the plan.
A [provider-assigned NIC address](https://raw.githubusercontent.com/bpg/terraform-provider-proxmox/v0.106.0/docs/resources/virtual_environment_vm.md)
can be unknown at creation. The checker compares a known planned MAC with the provider after installation.
Unknown required fields, incomplete plans, deletions and replacements stop this comparison.
Each VM must resolve to a different planned node. Two members inheriting the same default
fail this check. Map the nodes to independent physical hosts before approving placement.
An initial plan cannot establish ongoing HA enforcement.
Review the full plan separately, including data, clone and device changes.

For every member, the planned values and change result must agree on one clone with
`full = true`. New VMs require the selected template `vm_id` and resolved source `node_name`
(null for local cloning).

**After template rotation**, the VM module ignores changes to `clone` on existing guests.
For a no-op or in-place update, the checker accepts a different source VMID only when the
same guest VMID and name retain the same full clone, source VMID and named source node
across the prior values, change result and final plan. Imports cannot use this exception.
Review the members counted by `plan.priorSourceMembers` against their original creation
records. The current approved source governs new creations. Rotating it cannot upgrade a
guest or convert a linked clone.

## Record current observations

For the same reviewed plan, collect the current provider and guest results independently.
Record the operator, target cluster, approved change, applied binary digest, source and IaC revisions,
tool versions and capture times with the private evidence. Keep the provider and guest reads close
enough to describe one stable state. Recollect both if ownership changes during collection.

Create `$EVIDENCE/observed.json` as a JSON object. Use the reviewed `plan.planSHA256` for
`planSHA256` and `binding.bindingSHA256` for `bindingSHA256` when starting this capture.
Set `observedAt` to the oldest observation time in ISO 8601 with its UTC offset. Add both arrays below,
with one object per member. Preserve original readings privately. Never derive observed values from Terraform.

| Array | Fields in each object | Read from |
| --- | --- | --- |
| `proxmox` | Numeric `vmid`, `name`, `node`, `type`, `status`, boolean `template` | Current Proxmox VM inventory. Normalize the provider's template flag to a JSON boolean. |
| `proxmox` | `network` object containing **all** `netN` keys and their original configuration strings, plus sibling `ipconfig0` string | [Current VM configuration](../operations/01-hosting/vmid-data-disks.md) from `qm config "$VMID" --current 1` on its current node. Exclude credentials and unrelated configuration. |
| `guests` | `inventoryName`, `device`, `mac`, `ipv4` array of every IPv4 address with prefix on that NIC, `defaultRoutes` array with `dev` and `gateway` for every IPv4 default | On each independently identified guest, inspect `ip -j link`, `ip -j -4 address` and `ip -j -4 route show default`. Include the VIP on its actual owner. |
| `guests` | `squid` and `keepalived` service states, integer `squidPort` | Read `systemctl is-active` for each unit separately. Check the actual Squid TCP listener with `ss -ltnp` under approved access. |

For the redundant cache, include the [Platform host and HA evidence](implementation-binding.md#check-a-protected-vm-group)
in this same observation. The cache checker delegates placement and rule verification to
Platform. Retake the complete sample after a move before accepting protection.

## Compare after installation

Use the same paths and set `AGE_SECONDS` to the site's approved evidence lifetime in seconds.
Save each attempt separately. The following command records the first comparison.

```bash
"${cache_check[@]}" --observation "$EVIDENCE/observed.json" \
  --max-observation-age "${AGE_SECONDS:?set the approved lifetime}" \
  > "$EVIDENCE/comparison.json" && cat "$EVIDENCE/comparison.json"
```

## Interpret the result

Read the JSON even on failure. A nonzero exit leaves that scope open. Resolve missing or conflicting
evidence at its owner. Recheck a changed plan and collect fresh observations without relabeling old results.
The digests bind the supplied files and model inputs. They cannot authenticate the collector or prove
the reviewed binary was applied.

A passing `observation` joins VMID and name to Proxmox and the VirtIO MAC to the guest. It checks
the selected bridge or VNet, guest tag, NIC firewall flag, cloud-init address and gateway,
actual address and default route, active services, Squid port and exactly one VIP owner.
`differentNodeFromPlan` counts host changes because Proxmox owns later placement.
`observation.separation` reports `observed` for an accepted group and `not-applicable`
for a standalone guest. This is a healthy-state check. A degraded pair with one survivor
can serve clients but cannot pass restored protection until both guests qualify again.

**Check DNS separately.** Compare each guest's active resolver addresses with the approved
network settings. From an approved client, query the site DNS service for
`cache_proxy_fqdn` and compare the answer with the VIP. Record both observations and the
resolver used. The [deployment check](../../tier-2/ansible/playbooks/deployment/outbound-cache.yml)
can warn on a failed name lookup while the direct-IP check succeeds. A local hosts entry,
an SDN subnet lookup or a successful IP request leaves DNS publication unverified.

**Verify boot disk independence separately.** For each VMID, keep the approved source and
creation record with the current `scsi0` volume ID and storage provider evidence showing
that the disk can operate without the template volume or its snapshots. Keep this evidence
outside `observed.json`. Passing all three checks alone cannot establish disk independence.

Verify the node-to-asset mapping at its source. This snapshot leaves firewall enforcement, end-to-end
retrieval, cache reuse, client trust, failover and recovery to the
[owning cases](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml).

Run `python3 -m unittest discover -s tests -p test_cache_readback.py` for
[synthetic acceptance and refusal cases](../../tests/test_cache_readback.py).
