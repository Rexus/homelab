# Generated repository model

## Table of contents

- [Purpose and prerequisites](#purpose-and-prerequisites)
- [Prefix casing](#prefix-casing)
- [Repository ownership](#repository-ownership)
- [Licensing and attribution](#licensing-and-attribution)
- [Inventory contract](#inventory-contract)
- [Setup ownership](#setup-ownership)
- [Run the generated automation](#run-the-generated-automation)
- [Shared code and recovery](#shared-code-and-recovery)
- [Refresh and local ownership](#refresh-and-local-ownership)
- [Automation ownership upgrade](#automation-ownership-upgrade)
- [Edge ownership upgrade](#edge-ownership-upgrade)
- [Terraform layout upgrade](#terraform-layout-upgrade)
- [Implementation scope](#implementation-scope)
- [Tier 1 Flux adoption and refresh](#tier-1-flux-adoption-and-refresh)
- [References](#references)

## Purpose and prerequisites

### 1. Prepare Python and PyYAML

The generator requires Python 3.9 or later and PyYAML. An existing Python
environment containing PyYAML needs no additional install. If it is missing:

Run from **upstream kit root**.

```bash
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install -r scripts/tier-repos/requirements.txt
```

Native Windows can invoke
`python scripts/tier-repos/generate.py` with the same arguments. Run deployments
from Linux or WSL with the [deployment tooling](local-setup.md).
The virtual-environment commands above use Bash on Linux/WSL; activate the same
environment before later generation or refresh. Install the OS Python venv package
first if `python3 -m venv` is unavailable; do not bypass managed-system Python protections.

### 2. Generate the collection

Run from **upstream kit root**:

```bash
bash scripts/init-tier-repos.sh
```

Use `--prefix HomeLab` for HomeLab document headings and lowercase `homelab-*` folders.
Use `--root /path/to/parent` to choose the parent directory; the default is beside this kit checkout.
Add `--dry-run` for an optional preview. Reuse these selections during refresh.

Generation needs no server, provider credentials, or hosted source control.
It creates directories and files; it does not initialize Git or create remotes.

### 3. Set local standards and follow the owning repository

Edit **`<prefix>-architecture/platform-standards.md`** for local names and network/storage choices.
Record design selections in **`<prefix>-architecture/docs/README.md`** and completed paths and options
in **`<prefix>-architecture/deployments.md`**.
Then follow **`<prefix>-tier-0/README.md`** and the
[foundation steps](../03-deployment/foundation/README.md).
If a bootstrap host is not prepared, complete that guide before attempting deployment commands.

## Prefix casing

`<prefix>` in repository paths denotes the lowercase project prefix; the default is `homelab`.
`--prefix` preserves the selected display spelling in README headings and project
records; collection/repository folders, sibling links and commands use lowercase.
For example, `--prefix HomeLab` produces headings such as `HomeLab Tier 0` inside
the corresponding lowercase repository folders.
The supplied `--root` path is not renamed or lowercased.

Existing mixed-case folders are **not renamed automatically**. Generation and refresh
stop before writing when a collection or repository sibling differs only in case;
do not create a second collection or initialize a fresh state to work around this check.
For an older collection:

1. Stop automation and back up all repository contents, local inputs and original state.
2. Rename the collection and all five repository folders to lowercase. On a case-insensitive
   filesystem, use a temporary intermediate name when required. Preserve `.git`, ignored
   files and state; do not copy only tracked files into a new checkout.
3. Update project-owned README links, commands, CI working directories and explicit absolute
   paths. Confirm that backend paths still select the **original state**, then run refresh
   with the original display prefix, `--root` and `--dry-run` before applying the refresh.

Refresh can update unchanged generated helpers/auto-docs to lowercase references;
project-owned READMEs and local documentation remain untouched. They may retain older
mixed-case links until explicitly edited. Rerunning with another casing of the same
prefix reuses the lowercase directories and does not rewrite those owned documents.

## Repository ownership

| Repository | Owns |
| --- | --- |
| `<prefix>-tier-0` | control service code and inputs, host administration, complete template workflows, bootstrap |
| `<prefix>-tier-1` | platform service playbooks and roles, inventory, Terraform roots, cluster definitions |
| `<prefix>-tier-2` | public edge/cache and workload playbooks, inventory, Terraform roots, project and application definitions |
| `<prefix>-shared` | baseline roles, common helpers, sizes, image and platform references |
| `<prefix>-architecture` | maintained auto-docs, design selections, `deployments.md` completion checklist and platform standards |

The collection directory groups five sibling repositories and is not itself a
Git repository:

```text
parent/
  upstream-kit/
  <prefix>-iac/
    <prefix>-tier-0/
    <prefix>-tier-1/
    <prefix>-tier-2/
    <prefix>-shared/
    <prefix>-architecture/
```

Each child can have its own private Git history and remote. Generation does
not nest a collection repository around them or move existing checkouts.
Shared **code** is separate from shared **services**: a platform service still
has an owning tier, inventory, and state.

Tier 0 owns hardware-facing administration and all VM template lifecycles.
Tier-local workload definitions and state roots remain in place; they are not
a grant of infrastructure privileges to repository users. Commands are operator-run
or executed through the explicitly trusted Stage 9 infrastructure project. Its
GitLab/control-plane administrators are then Tier 0 authorities, not ordinary tenants.
Future bounded self-service accepts data-only workload requests, not arbitrary code; see
[Infrastructure control](../08-reference/capabilities/04-hosting/02-provisioning.md).

The upstream source already has this split: `tier-0/`, `tier-1/`, `tier-2/`,
and `shared/` map directly to their prefixed repository names. The generator
copies those payloads and adjusts sibling shared paths; it does not partition
an aggregate inventory or define setups in Python. Each source tier owns its
`.deployment-setups`, inventory example, and Terraform roots. See the
[source layout](code-layout.md) for maintenance paths.

Each tier has the same operational layout:

```text
<prefix>-tier-N/
  .deployment-setups
  .generated-files.json
  env.local.example
  docs/
    README.md
    architecture/README.md         # selected domain designs
    deployment/README.md           # installation and acceptance
    development/README.md          # changes and validation
    administration/README.md       # maintenance and recovery
  ansible/
    ansible.cfg
    playbooks/control-node.yml
    playbooks/<setup>.yml
    playbooks/deployment/           # named recipes; legacy setup plays import these
    playbooks/maintenance/          # supported operations using the same roles
    roles/                         # service-specific roles where needed
    inventory/hosts.yml.example
    group_vars/all.yml.example
    group_vars/all.env.yml.example
    group_vars/<setup>.yml.example
  terraform/
    modules/                       # tier-owned inventory resolver and VM/LXC resources
    common.tfvars.example
    deployments/<setup>/           # runnable root modules
      main.tf
      providers.tf
      versions.tf
      variables.tf
      terraform.tfvars.example
  scripts/
    check-shared.sh
    init-local-files.sh
    deploy.sh
```

The initializer creates ignored working files from these examples. It creates
only setups listed in that tier's `.deployment-setups`. Actual credentials,
inventory, group vars, state, and local overrides are never copied from upstream.

Every root README is a developer-owned starter, not a refresh target. The
architecture repository includes `platform-standards.md` and project
selections in `docs/README.md` alongside the `docs/auto-docs/` manual. Start with
[Project documentation](project-documentation.md) for that layout and existing-collection upgrades.

## Licensing and attribution

The generator does not create a project-wide `LICENSE`. Repository owners
determine the terms for independently authored project content.

| Path | Scope | Refresh behavior |
| --- | --- | --- |
| Root `LICENSE`, when added by the project | Project-selected terms | Never created, replaced, or deleted by generation |
| Root `UPSTREAM-NOTICE` | Attribution and MIT terms for material inherited from this kit | Preserve existing edits; restore the current notice when missing |
| Architecture `docs/auto-docs/LICENSE` | Upstream license for copied reference guides | Preserve existing edits; restore the current license when missing |

The upstream MIT notice must remain with copied or substantially derived
material, including automation; omitting a project-wide license does not remove
those upstream terms. [3] Neither notice selects a license for independently
authored project content.

Older collections received the upstream `LICENSE` at every repository root.
Refresh leaves these files and any recorded deletions unchanged, removes them
from managed hashes, and reports the transition for review. After checking
the scoped upstream notices, project owners can retain, replace, or remove the
old root license according to the project's licensing decision. Existing owned
READMEs remain unchanged; their licensing text requires manual review.

## Inventory contract

There are three independent inventories, one per tier. Within each tier,
Terraform and Ansible consume the **same** inventory and group vars. Terraform
does not generate a second inventory after provisioning.


<a id="reference-inventory-contract"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":20,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  Inputs["Owning tier: inventory and group vars"] --> TF["Terraform guest resolution"]
  Inputs --> Ansible["Ansible configuration"]
  Hardware["Owning tier: hardware and network tfvars"] --> TF
  Shared["Shared: sizes, image/platform references, baseline helpers"] --> TF
  Shared --> Ansible
  Services["Owning tier: service playbooks and roles"] --> Ansible
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  class Inputs,Hardware data
  classDef action fill:#fcebdc,stroke:#a16c43,color:#5b3921
  classDef ownership fill:#f3f1ed,stroke:#8b857c,color:#3f3a34
  class TF,Ansible action
  class Services services
  class Shared ownership
```

*Figure: The owning tier supplies one inventory to provisioning and configuration. Shared contributes
reusable references and behavior; the tier keeps guest definitions and state.*

| File in the owning tier | Responsibility |
| --- | --- |
| `ansible/inventory/hosts.yml` | stable logical host keys and service groups |
| `ansible/group_vars/all.yml` | hostname decoration, domain, connection and baseline settings |
| `ansible/group_vars/<setup>.yml` | `platform_host_ips` and service settings |
| shared `config/platform.tfvars` | common storage, initial placement and network references, with tier overrides |
| `terraform/common.tfvars` | tier-specific networks and overrides of shared network/platform/template values |
| `terraform/deployments/<setup>/terraform.tfvars` | VM/LXC definitions keyed by those inventory host keys |

The tier-local `environment_guests` module reads its YAML to resolve names
and IPs. The wrapper supplies the same ordered vars files to both tools:

1. `all.yml`
2. `<setup>.yml`
3. `all.<env>.yml`, when `--env` is used
4. `<setup>.<env>.yml`, when `--env` is used
5. any `--ansible-vars` files, in command-line order

Later top-level values replace earlier ones. Supply the complete
`platform_host_ips` map in an overlay; partial maps are not recursively merged.
Setup stems use underscores for `podman_runner`, `immutable_template`, and
`template_refresh`, matching the upstream conventions.

State and Terraform working data stay under each tier's
`.terraform/state/<setup>/<environment>/` and
`.terraform/data/<setup>/<environment>/`. `--env test` and production therefore
remain separate within each of the three repositories.

Shared never owns inventory, guest network assignments, Terraform resources, or state.
Common non-secret infrastructure references follow the [platform input contract](../08-reference/platform-inputs.md).
The Kubernetes implementation currently uses Talos and each owning tier's inventory, but
not Ansible guest configuration. Its
[separate root and command](../03-deployment/stage-04-kubernetes/procedures/talos-terraform.md) consume Talos groups
and IP reservations, with state at `.terraform/state/talos/terraform.tfstate`.

NetBox or another inventory application is a Stage 6 documentation service.
Recovery uses local tier inputs and operator-held material without querying it.
An exported inventory snapshot can be reviewed into a tier later; the generator
does not implement a live inventory-application integration.

## Setup ownership

Each tier's `.deployment-setups` registers its Linux guest workflows. The
[IaC capability map](../03-deployment/README.md#iac-capability-map) owns the complete
entry-point/guide list, including Terraform-only cluster and policy roots.

**Existing collections:** refresh preserves the project-owned `.deployment-setups`.
Before adopting a newly supplied setup, review its new root, playbook, examples,
inventory groups and control-node mapping, then add that setup name to the owning
tier's local registration file if absent. Initialize only after this review.
Do not replace the complete file or transfer existing resources/state implicitly.

Tier 0 also owns the template module, publication script, Packer definitions,
`terraform/deployments/templates/`, `templates/proxmox.yml.example`, and the seed-only
`ci/gitlab-templates.yml.example`. The
[template publisher](../05-operations/01-hosting/templates/template-lifecycle.md) is a separate
Terraform-only workflow for unbooted AlmaLinux, Rocky Linux, Debian, and Talos images;
it is not a Linux guest setup in `.deployment-setups`. Its catalog has no guest
IPs or credentials. Template-builder VMs retain the normal inventory contract.

The setup name describes a capability; its tier describes the instance's
potential impact and ownership. Connected identity authorities, privileged
secret systems, signing services, and hypervisor administration can belong in
Tier 0. Application-scoped variants may belong in another tier. Isolate offline
root keys and custody separately; being online does not make a system Tier 1.

The generator preserves reference network values. Review bridge, subnet,
gateway, template, and VMID values against the actual environment.

Use the [network plan](../08-reference/capabilities/05-networking/README.md#example-network-plan) and
[firewall policy](../08-reference/capabilities/05-networking/01-firewall-policy.md) to prepare those attachments.
Tier numbers do not determine zones or subnets. Matching logical network keys
also do not imply a shared network; generation does not configure isolation.

To deploy a capability in another tier, add its Terraform root and example
vars there, register it in `.deployment-setups`, and add its playbook and precheck
mapping. Add only that tier's hosts and IPs. Extract common roles only when
multiple tiers need them; Terraform resource modules stay in each tier. Give it distinct resource IDs
and state; do not transfer ownership by applying a second state to existing VMs.

The Tier 0 `hsm` run targets HSM hosts only. Its optional private `ingress.yml`
is a separate snippet-rendering operation, not the public Tier 2 edge deployment.
Connected service endpoints and private frontends need an explicit interface
policy. Offline custody must never become a connected backend.

## Run the generated automation

First complete Tier 0's [foundation template publication](../05-operations/01-hosting/templates/template-lifecycle.md#local-workflow)
and verify the template IDs in the consuming tier's mappings. Hosted CI and the
control cluster are not prerequisites for that local workflow.

Initialize local working files from the Tier 0 repository root:

Run from **`<prefix>-tier-0/`**.

```bash
bash scripts/init-local-files.sh --setup syslog
```

Edit in **`<prefix>-tier-0/`**.

- `.env.local`: actual API endpoint, token and public-key paths
- `terraform/common.tfvars`: selected private network attachment
- `terraform/deployments/syslog/terraform.tfvars`: log-1 VMID, sizing, storage and data disk
- `ansible/inventory/hosts.yml`: `foundation_logging` host membership
- `ansible/group_vars/all.yml`: domain and SSH account
- `ansible/group_vars/syslog.yml`: reserved log-1 IP; receiver settings follow later

Confirm network placement and permissions before provisioning.
This uses the same base context as [Stage 3 logging](../03-deployment/stage-03-logging/README.md).
For a disposable environment, retain the same `--env` on every command and complete
[environment isolation](../08-reference/repository-scripts.md#environment-isolation) first.

Run from **`<prefix>-tier-0/`**.

```bash
bash scripts/deploy.sh syslog --terraform-only
```

Terraform displays its plan and asks for `yes` before provisioning. Add `--plan-only` for
an optional preview, or `--auto-approve` only in approved unattended CI.
Then follow Stage 3's storage/TLS inputs and Ansible steps; the recipe prepares the selected data disk.
The existing [script options](../08-reference/repository-scripts.md) apply in every tier.
In a private source checkout, start in `tier-0/` and use
`bash scripts/init-local-files.sh` or `bash scripts/deploy.sh ...`.
These same tier-local shortcuts work in generated repositories and delegate to Shared.
The kit root is not a deployment context.

## Shared code and recovery

Shared scripts detect the tier root from the current working directory and
check the shared code before running. The tier's `scripts/` entry points remain
shortcuts to that same implementation and also work from other directories.
Run direct shared-script commands from the tier root. Ansible
uses tier-local service playbooks and roles, with shared baseline roles as a
fallback. Each tier's precheck imports the common checks with its own collection
requirements. The generated config uses Ansible's native role path. [1]

Tier 0's `scripts/proxmox-templates.sh` is a separate local command with a local
Terraform module; image publication needs no shared checkout. Run it from the
Tier 0 root in both source and generated layouts.

Linux Terraform roots use tier-local sources such as `../../modules/environment_guests`.
Terraform resolves local module paths relative to the calling module. [2]
The VM/LXC modules read shared `config/guest-sizes.json`; the wrappers load the
shared template catalog. Shared contains data and helpers, not Terraform modules.

Keep the sibling names stable. Arbitrary `SHARED_REPO_DIR` overrides are not
supported because both tools must resolve the same code checkout. Record a
reviewed shared revision in environment decisions and retain that checkout,
required providers, collections, images, and recovery inputs outside the systems
being recovered. Keep an offline copy where the recovery design requires it.
An available local copy is required; a running source-control service is not.
Repository separation scopes automation inputs, but does not enforce permissions
or network policy by itself.

## Refresh and local ownership

Follow **1–3** below to refresh. The following tables define what is updated or preserved.

### 1. Select the existing collection

Use the reviewed **upstream kit checkout**, with the same `--prefix` and `--root` values used at creation.
Keep the current collection, ignored inputs and original state. Choose **2a** or **2b** next.

### 2a. Refresh with automatic code backups

Run from **upstream kit root**:

```bash
bash scripts/init-tier-repos.sh --refresh
```

Include customized `--prefix` and `--root` values on this command. Optional preview: add `--dry-run`.
Edited kit automation is backed up before replacement. Example files are replaced with current kit versions;
live configuration and project records are preserved.
Continue at **3**.

### 2b. Review each edited automation file interactively

Run from **upstream kit root**, including the same collection-selection flags:

```bash
bash scripts/init-tier-repos.sh --refresh --code-conflicts ask
```

Compare the shown local path with the rendered kit version. Enter `p` to preserve or `r` to replace with
a backup; Enter preserves. This option requires a terminal. For CI, use the default `replace` policy
or select `--code-conflicts preserve`; dry runs never prompt. Continue at **3**.

### 3. Review the final report

Review yellow preserved differences and updated-example comparisons, red retired files and
any replacement backup paths. Compare each flagged live file with its current example and merge
required settings manually. Automatic cleanup is confined to obsolete auto-docs; review retired
files elsewhere manually. Follow the owning stage's checks before executing changed automation.
Refresh itself runs neither deployment nor local-file initialization.

### Ownership rules

Tier/Shared repositories receive project-owned design and operating records.
The architecture repository starts with `README.md`, `platform-standards.md`,
`deployments.md` (completed paths and options) and `docs/README.md` (design selections and navigation).
After a successful installation, check the matching deployment entry; Terraform-only completion can
still leave service configuration pending. Keep acceptance evidence in project operating records.
For an older collection, transfer any checks from `docs/README.md` to `deployments.md` once;
refresh preserves both existing records rather than merging their progress.
Its `docs/auto-docs/` is the full maintained manual, not another local documentation hierarchy.
Add local exceptions/runbooks as needed; no domain, workflow or site skeletons are generated there.
Existing collections keep project documents outside `docs/auto-docs/`;
consolidation there is a manual review. Missing current starter files are restored. See the
[compact documentation model](project-documentation.md). The shared
`config/platform.tfvars` profile is also seeded when missing. Refresh preserves their
existing edits; deleting a current generated file resets it to its current template on refresh.
Existing READMEs need manual navigation updates.
When adopting the profile in an older collection, existing common inputs still
override it. See [migration guidance](../08-reference/platform-inputs.md#existing-collections).

The shared `templates/proxmox-catalog.tfvars` is seeded when missing as project-owned,
like root READMEs. It holds approved consumer references, not template recipes
or guest inventory. Tier 0 controls promotion; all tiers consume the same file.
Refresh preserves its existing contents and recreates the starter catalog if missing. See the
[catalog contract](../08-reference/template-catalog.md).

Kit automation updates on refresh, including edited playbooks such as
`ansible/playbooks/deployment/bootstrap-software-intake.yml`. Before replacing local edits,
refresh saves the previous contents under the collection's `.refresh-backups/` directory.

`.generated-files.json` records hashes for generated code, examples, launchers,
and documentation. Keep it with the downstream repository.
Generated `.gitattributes` keeps text files at LF line endings so checkout on
another operating system does not invalidate those hashes or break Bash scripts.

| File condition | Refresh behavior |
| --- | --- |
| New upstream file, never generated at that path | create it |
| Managed file still matches its recorded generated hash | update from the kit |
| Edited kit automation with a recorded generation hash | back up the local version, then update; `--code-conflicts` selects another policy |
| Current `*.example` file, including edited or formerly project-owned examples | replace with the current kit version; flag an existing live counterpart for comparison |
| Edited configuration or unrecognized existing file other than a current example | preserve; report a yellow difference |
| Current generated file deleted locally, including a project-owned starter | recreate from the current template |
| File under `docs/auto-docs/` outside the current generation | remove it, even if edited or untracked; prune empty directories |
| Previously generated file outside the current generation and outside auto-docs | retain; report an existing file in red |
| Live inventory, local vars, credentials, state | never targeted |
| Root READMEs, project docs, bootstrap/cluster skeletons, `.deployment-setups` | seed when missing; preserve existing contents |

Kit automation includes scripts, Ansible playbooks/roles (including role defaults and templates),
product vars and dependency manifests, Terraform `.tf`/provider lock files, and Packer recipes.
Put site values in local inventory, group vars, tfvars and profiles. Current `*.example` files are
kit-owned references and refresh even with `--code-conflicts preserve` or `ask`. This also adopts
older examples recorded as project-owned or absent from the manifest. Their local edits are not retained.
`ansible.cfg`, shared sizes/profiles/catalogs and project-owned records remain protected.
New project playbooks, roles and modules at paths the kit does not generate remain untouched.

Source files retain their syntax and use the manifest for provenance. Every
auto-doc has a visible do-not-edit notice. A marker alone never
authorizes overwriting a file. Files produced by the older marker-only
generator are preserved when their origin cannot be verified by the manifest, except current `*.example` targets.
Only `docs/auto-docs/` is automatically cleaned. Its expected paths come from the current manual,
including assets, its license, and compatibility pages at the former unnumbered and numbered paths.

Deployment folders use `stage-01` through `stage-10`. Refresh publishes the padded paths and retains
redirect pages where project documents still reference an older stage path. Project-authored links
remain untouched; follow the current deployment index or update those links during local documentation review.
These pages retain section anchors and link to current guides; former asset paths also remain available.
Current capability references live in `08-reference/capabilities/`; `03-deployment/` and
`05-operations/` contain installation and operating guides.
Retired numbered paths are kept only while project Markdown records link to them;
legacy routes remain in the separate `architecture/`, `administration/` and
`04-administration/`, `deployment/` and `02-deployment/` compatibility areas. Refresh preserves those project records and
removes unused numbered aliases rather than recreating obsolete chapter folders.
Older retired paths outside this compatibility set are removed. Existing edits to current
auto-docs remain preserved and appear in yellow. Review older project README links against the
reported replacement guides after removing retired paths. Refresh does not merge edits or commit changes.
Keep local designs in `docs/architecture/`, procedures in `docs/deployment/`,
`docs/development/` and `docs/administration/`, and project conventions in
`platform-standards.md`; upstream guidance updates under `docs/auto-docs/`.
Keep local values in the working file without `.example`. Use `--code-conflicts preserve` when developing
changes inside existing kit modules or playbooks; upstream fixes then require manual integration.

To reset a generated file, delete it and run the same refresh command. This restores the **current
starter**, not deleted local choices. Review restored catalogs, profiles and deployment registrations
before use. Actual local inventory, credentials and state require their own backups and are not regenerated.

### Refresh review summary

After all selected repositories finish, refresh prints one final review list:

The yellow/red review covers automation and configuration. README files and prose documentation
(`.md`, `.rst`, `.adoc`) are omitted, including their routine `preserve` messages. Their ownership
and contents remain unchanged. Configurations such as `.deployment-setups`, YAML/HCL examples and
Python requirement files remain visible; obsolete auto-docs cleanup is still reported.
When an example changes or is restored, an existing adjacent working file gets a yellow notice with
the current example path. `env.local.example` points to `.env.local`. Unchanged examples do not repeat
these notices. Refresh prints paths only; it never displays a live configuration's contents or merges
its values. Dry runs show planned example paths without replacing files.

| Label / terminal color | Meaning | Comparison reference |
| --- | --- | --- |
| `YELLOW` | A current automation/configuration target differs but was preserved: local edit, project-owned configuration or unverified existing file | Exact rendered template and its upstream source |
| `YELLOW` with `example refreshed` | An updated example has a matching local working file | The refreshed example beside that file; review and merge required changes locally |
| `RED` | Formerly generated automation/configuration outside auto-docs remains outside the current fresh generation | Review its consumers and local ownership before cleanup |
| `REMOVED` / `WOULD REMOVE` (red) | Obsolete or extra file inside auto-docs, removed during refresh or listed by dry run | Current guide location when a known move exists |
| `REPLACED` / `WOULD REPLACE` (cyan) | Edited kit automation updated or scheduled for update | Previous local version's backup path |

Outside auto-docs, untracked project additions, private inputs and state are not classified as retired.
That review uses the generation manifest; extra project files are retained. Inside `docs/auto-docs/`,
every file outside the current generated manual is removed. Keep local documents outside that directory.

Backups contain the previous local bytes and live outside all generated Git repositories:

```text
<prefix>-iac/.refresh-backups/<repository>/<relative-path>.<sha256>.bak
```

Names include a content hash, so later refreshes do not overwrite earlier versions. The final report
prints each backup path for comparison or recovery of selected local edits. Backups request owner-only
POSIX permissions; Windows uses the collection's existing ACLs. A failed backup stops replacement.
A dry run only prints the planned path.

Rendered comparison files are saved under the collection, outside every Git repository:

```text
<prefix>-iac/.refresh-review/<prefix>-tier-0/<original-relative-path>
```

They contain the **current generated version**, including the selected prefix and path substitutions.
Existing comparison files are replaced by the next applicable refresh; local repository files remain
protected by the normal ownership rules. These are diff inputs, not another deployment checkout.
Use the latest report's paths; older, unlisted comparison files may remain for manual cleanup.
For example, compare the printed paths with:

Run on **the workstation holding the generated collection**.

```bash
read -r -p 'Preserved local file path: ' LOCAL_FILE
read -r -p 'Rendered template path from the review report: ' CURRENT_TEMPLATE
git diff --no-index -- "$LOCAL_FILE" "$CURRENT_TEMPLATE"
```

`git diff` returns `1` when differences exist. Missing current files are recreated directly;
they do not need a yellow comparison entry.

| Option/environment | Behavior |
| --- | --- |
| `--color auto` (default) | Yellow/red ANSI colors on an interactive terminal; plain labels in captured output |
| `NO_COLOR` or `TERM=dumb` | Disable automatic colors |
| `--color always` / `--color never` | Explicitly force or disable colors, including pipeline output |
| `--code-conflicts replace` (default) | Back up and replace edited, manifest-tracked kit automation |
| `--code-conflicts preserve` | Keep edited automation; report yellow differences and rendered comparison templates |
| `--code-conflicts ask` | Interactive preserve/replace choice for edited automation; Enter preserves |
| `--dry-run` | Write nothing, including review files; yellow entries point to the upstream source instead |

The raw source can contain template variables. Run refresh without `--dry-run` for an exact rendered
comparison. `--repo` limits both refresh and the final report to the selected repositories.

Existing READMEs become owned without being rewritten. Earlier
`docs/generated/upstream/` copies remain untouched; follow the
[documentation upgrade steps](project-documentation.md#existing-collections)
to update local links and review legacy docs.

For an older flat layout, move the existing child checkouts together into the
collection directory before refreshing, preserving their manifests, local files,
and Git histories. The generator does not move or import those repositories.

Older collections placed template builder setups in Tier 1. Refresh adds the
new Tier 0 roots without moving live inputs/state or editing owned setup lists.
Follow the [template ownership migration](../05-operations/01-hosting/templates/template-lifecycle.md#existing-collections)
before applying them. Old files are preserved for review, not silently retired.

Generation never imports or moves local data. Private copies of the former
aggregate source tree need a deliberate migration of ignored files and state
into the owning tier. For earlier tier-local Terraform layouts, follow the
[layout upgrade](#terraform-layout-upgrade) before deployment.

## Automation ownership upgrade

Older collections kept all service roles, playbooks, Packer definitions, and
template publication code in shared; later versions retained guest Terraform
modules there. Refresh creates these at their owning-tier
paths but preserves the old shared files, even when unchanged. It reports them
for review; it does not merge customizations into the new locations.

Before deploying after this update:

1. Refresh all five repositories together and review preserved-file reports.
2. Compare old shared files with the new tier files and port local changes.
   Check locally edited `ansible.cfg`, wrappers, and prechecks: service playbooks
   now live in the tier, with local roles searched before shared baseline roles.
   Check edited Terraform callers too: guest modules now use `../../modules/`
   within the tier, and size profiles come from shared `config/guest-sizes.json`.
3. Update developer-owned READMEs and CI jobs. Template jobs run
   `bash scripts/proxmox-templates.sh` from Tier 0 and no longer need a shared
   checkout or `TIER0_SHARED_COMMIT`. Live CI configuration is not overwritten; CI examples refresh.
4. Discard old saved plans, reinitialize module sources, and replan from the owning
   tier using existing state. Moving guest/template module sources does not change
   module/resource addresses; no `state mv` is needed for this code-only move.
   Require a no-change plan for existing resources; stop on unexpected replacements.
   No inventory, credentials, or state is moved by this code-only update.
5. After checking all consumers, retire old shared copies manually. Do not leave
   competing old and new jobs active against the same infrastructure.

If template-builder inputs and state still belong to Tier 1, also complete the
separate [template ownership migration](../05-operations/01-hosting/templates/template-lifecycle.md#existing-collections).

Existing inventories and owned READMEs are never merged. For the new Talos root,
follow [initialization](../03-deployment/stage-04-kubernetes/procedures/talos-terraform.md#configure) and add its groups
to Tier 0's existing inventory. Empty legacy `bootstrap/proxmox/` and
`bootstrap/talos/` starters remain preserved; retire them after review. Customized
roots with live resources require explicit state/resource adoption, not a second
apply from an empty state. Shared legacy inventories must be migrated deliberately
to their owning tiers before retiring the old copies.

## Edge ownership upgrade

Public `edge` and ordinary `cache` deployments now belong to Tier 2. Tier 1
retains general build runners and authoritative mirrors on its separate DMZ
subnet. Private signing ingress belongs to Tier 0, never the public edge set.

Refresh adds the new source paths but preserves existing registrations, live
inputs, local code and state. It reports old Tier 1 roots or missing Tier 2
setup registrations. It does not transfer resources between state files.

1. Freeze the affected deployments and back up both tiers' state and local inputs.
2. Review local changes before transferring edge/cache code, matching inventory
   groups, group vars and network references into Tier 2. Reconcile `.deployment-setups`
   and the control-node collection mapping in both repos. Keep one inventory owner per host.
3. Retain each deployment's backend, workspace and resource addresses. Move its
   local state/data only under an approved migration, or deliberately reconnect
   the existing remote backend; never initialize a second empty state for live VMs.
4. Review a plan with no duplicate creates or unintended destroys before resuming.
   Retire old roots and registrations only after independent recovery is verified.

Runner DMZ addresses and renamed edge VIP labels are starter values only;
existing deployments need a separately planned network/configuration migration.
HSM signing retains an independent Tier 0 path on its capacity-sized service
pool. The optional Tier 0 snippet renderer now targets `hsm_gateways`, is
disabled by default and requires explicit HA/readiness acknowledgements.
It installs no service, frontend or VIP. Retire any previous separate frontend
group only after reviewing local integration. Refresh preserves live inventories
and backs up replaced code edits; it does not migrate live group membership or endpoints.

## Terraform layout upgrade

All runnable Terraform roots now live under `terraform/deployments/`; modules
remain under `terraform/modules/`. Fresh collections already use this layout.
For an existing collection, refresh creates the new roots but **preserves the
old root code and operational inputs**. It reports legacy roots; updated commands
stop while old root configuration or `.tfvars` files remain, before seeding or
using new inputs. Review the refresh report: current kit-managed commands can update with backups,
while preserved/unrecognized local commands still require review under the refresh ownership rules.

| Previous tier-relative root | Current root |
| --- | --- |
| `terraform/environments/<setup>/` | `terraform/deployments/<setup>/` |
| Tier 0 `terraform/talos/` | `terraform/deployments/kubernetes/` |
| Tier 0 `terraform/deployments/talos/` | `terraform/deployments/kubernetes/` |
| Tier 0 `terraform/templates/` | `terraform/deployments/templates/` |

1. Pause jobs and back up existing state and local inputs. Refresh all repositories;
   do not apply or initialize new example values as a migration.
2. Compare the old and new roots. Port the local `.tfvars`, environment overlays,
   overrides, lock-file choices, backend customizations, and code edits. Provider
   configuration is now in `providers.tf`; version/backend declarations are in
   `versions.tf`. Do not copy an old `main.tf` over these new files wholesale.
3. Adjust custom relative paths: Linux roots keep their depth. Moving the old
   `terraform/talos/` or `terraform/templates/` roots adds one level; renaming
   `terraform/deployments/talos/` to `kubernetes/` keeps the same depth.
   Inventory and catalogs stay where they were.
   Update owned READMEs, CI jobs, and cached lock-file paths.
4. Archive the old roots outside the active `terraform/` directory after comparing
   inputs and code. Remove saved plans and reinitialize using the **existing backend
   and state**, not an empty state. Do not copy old `.terraform/` caches into new roots.
5. Replan and require no unexpected resource changes before resuming jobs. Check
   that resource counts and backend identity match the previous deployment.

The supplied wrappers retain `.terraform/state/<setup>/<env>/terraform.tfstate`,
`.terraform/state/talos/terraform.tfstate`, and
`.terraform/state/proxmox-templates/terraform.tfstate`. `TEMPLATE_STATE_PATH`
still overrides the template state path. Module/resource addresses are unchanged;
the directory move alone requires no `state mv`. Custom backends and direct CLI
state locations must be carried forward explicitly. Never run old and new jobs
against the same infrastructure at the same time.

The cluster's public command is now `scripts/kubernetes-cluster.sh`;
`scripts/talos-cluster.sh` remains a compatibility delegate. Both commands stop
if either old cluster root contains configuration or inputs. Refresh preserves
those roots and creates the new one; port local changes before archiving the old
root. Existing Talos inventory groups, `ansible/group_vars/talos.yml`, saved-plan
paths, working-data paths, credentials, provider types, and resource addresses
are unchanged. Discard old saved plans and replan against the existing state.
This rename does not switch node OS or install a second cluster.

## Implementation scope

Generation includes Linux Terraform/Ansible setups, each tier's Kubernetes lifecycle
(currently Talos), split inventory examples, stateless shared automation/data,
and upstream documentation.
Native application recipes install the selected platform, identity, secrets,
delivery, Observability and lab capabilities. Their inputs stay tier-local;
Shared executes reusable roles. Selected fresh Tier 1 Kubernetes services use real native-renderer
Flux exports; other owned GitOps directories and the documentation website retain their documented
starter scope. Empty resource lists do not enforce a deployment sequence. See the
[stage map](../08-reference/implementation-support.md#stage-coverage).

Run the [repository verification suite](testing.md) against source and generated
output. Native validation is distinct from installation and operational acceptance.

## Tier 1 Flux adoption and refresh

Fresh Tier 1 examples explicitly choose Flux. Legacy role defaults remain Ansible; refresh preserves
existing local inputs, `clusters/`, project CI definitions and deployment records. Adding renderer,
worker or pipeline code is not permission to change existing live ownership.

1. Refresh and inspect the report. Review kit code separately from preserved project-authored cluster
   content/CI. Confirm the generated payload contains Shared `flux_payload` / `flux_maintenance`,
   product renderers, promotion role/worker/pipelines, recovery tool and required YAML/JSON/Dockerfile/
   license assets. File extensions alone do not establish inclusion; run source/generated checks.
2. Port bootstrap RBAC/canary and authored platform entry points deliberately. Render actual native
   services into a separate private configuration checkout with retained SOPS recipients. Include only
   selected stage/component entries; do not overwrite authored roots wholesale.
3. Separate bootstrap/platform and application Git project credentials. Retain exact immutable
   bootstrap and approved platform revisions plus the protected application branch. Supply the SOPS
   canary at the accepted bootstrap commit before bootstrap acceptance.
4. For existing resources follow [Flux adoption](../03-deployment/stage-07-delivery/procedures/flux-adoption.md):
   inventory releases/data, preserve identities/storage, disable former writers and revoke old direct
   Spinnaker credentials. Verify reconciliation and independent recovery. Do not uninstall stateful
   releases or bootstrap a second controller as a refresh shortcut.
5. Retain accepted source/artifact custody packages and record live evidence in the preserved
   architecture deployment record. List unresolved services as named transition exceptions.

Native exports write the selected component in the operator-selected private platform checkout.
Generator refresh does not publish commits, advance Flux sources, merge authored desired state or
restore product data. Use [external maintenance](../05-operations/05-delivery.md) for source changes.

## References

1. [Ansible configuration and relative paths](https://docs.ansible.com/projects/ansible/latest/reference_appendices/config.html#relative-paths-for-configuration), accessed 2026-09-15.
2. [Terraform module sources](https://developer.hashicorp.com/terraform/language/modules/configuration), accessed 2026-09-15.
3. [MIT License](https://opensource.org/license/mit), accessed 2026-10-08.
