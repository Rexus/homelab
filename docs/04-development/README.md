# Development

Start with the repository that owns the change. Follow its inputs, execution code
and checks; use the [native architecture](../../architecture/README.md) when changing a design boundary.

## Which repository?

The upstream kit supplies reusable code and examples. A generated collection holds
the private implementation and project decisions. Paths inside each tier remain
the same: upstream `tier-2/ansible/` becomes `<prefix>-tier-2/ansible/`.

<a id="reference-which-repository"></a>

| Scope | Named elements |
| --- | --- |
| Ungrouped | Upstream kit · Tier / Shared payloads, docs and templates<br>Repository generator · scripts/init-tier-repos.sh |
| &lt;prefix&gt;-iac / collection directory › Resource-owning repositories | &lt;prefix&gt;-tier-2 · Edge and lab resources<br>&lt;prefix&gt;-tier-1 · Shared platform services<br>&lt;prefix&gt;-tier-0 · Hosting and trust control |
| &lt;prefix&gt;-iac / collection directory › Reusable code and documentation | &lt;prefix&gt;-shared · Scripts, roles and stateless references<br>&lt;prefix&gt;-architecture · Project record and standards · docs/auto-docs/ manual |

| From | Relationship | To |
| --- | --- | --- |
| Resource-owning repositories | Uses code / references docs → | Reusable code and documentation |
| Upstream kit · Tier / Shared payloads, docs and templates | → | Repository generator · scripts/init-tier-repos.sh |
| Repository generator · scripts/init-tier-repos.sh | Generate / refresh → | &lt;prefix&gt;-iac / collection directory |

Generation creates three resource-owning tier repositories and two supporting repositories.
Each tier consumes shared code while retaining its own inventory and state.

**Code:** the upstream kit's `scripts/tier-repos/generate.py` and `payload.py`
implement the [generation contract](generated-repositories.md).
[Tier-local entry points](../../tier-2/scripts/deploy.sh) call Shared helpers.
This is a repository map,
not a network or deployment diagram. Inventory, resources and state stay tier-owned.
The collection directory is not itself a Git repository.

| Change | Edit in |
| --- | --- |
| Reusable fix or example for future projects | This upstream kit; verify generated output before publishing |
| Site names, IPs, guest sizes or application settings | The owning private tier repository |
| Common platform references or reusable role behavior | Shared; references may be project-owned, while managed code follows the refresh contract |
| Selected designs, standards and operating records | The architecture repository's project documents |
| Maintained manual | Upstream `docs/`; refresh copies it to `docs/auto-docs/` |

## Contents

- [Which repository?](#which-repository)
- [Where to edit](#where-to-edit)
- [Fast change loop](#fast-change-loop)
- [Exact references](#exact-references)

## Where to edit

| Immediate goal | Open next |
| --- | --- |
| Find the file behind a command or setting | [Code map](code-layout.md) |
| Add a guest, service configuration or separate setup | [Add a service](adding-service.md) |
| Trace a failure from its first error | [Find and fix a bug](debugging.md) |
| Prepare a checkout for development | [Local setup](local-setup.md) |
| Work before hosted source control exists | [Private repository workflow](repository-workflow.md) |
| Change a diagram alongside its code | [Diagram conventions](diagrams.md) |
| Navigate MBSE sources and views | [Architecture foundation](../../architecture/README.md) |
| Design and publish views with SkyView | [SkyView guide](skyview.md) and [publication workflow](../engineering/publication.md) |
| Reconcile model/code changes and assess evidence | [Implementation bindings](../engineering/implementation-binding.md) |
| Understand verification scope and gaps | [Verification strategy](../engineering/verification.md) |

## Fast change loop

1. Locate the owner and implementing files in the [code map](code-layout.md).
2. Edit the smallest responsible unit. Reuse an existing module, role or recipe;
   keep the deployment figure and inputs aligned when the topology changes.
3. Run the relevant [focused checks](testing.md), then review the diff.

Run from **the edited repository root**.

```bash
git diff --check
git diff --stat
```

For upstream generation changes, preview from **the upstream kit checkout**.

```bash
bash scripts/init-tier-repos.sh --dry-run
```

## Exact references

| Need | Authoritative reference |
| --- | --- |
| Input ownership, defaults and overrides | [Platform inputs](../08-reference/platform-inputs.md) |
| Proxmox guest and template IDs | [VMID convention](../02-conventions/vmid-convention.md) |
| Generator flags and refresh preservation | [Generated repositories](generated-repositories.md) |
| Command options and effects | [Repository scripts](../08-reference/repository-scripts.md) |
| Test dependencies, native tools and evidence | [Testing](testing.md) |
| Publishing and secret checks | [Secret scanning](secret-scanning.md) |
| Project-owned records and upstream references | [Project documentation](project-documentation.md) |
| Capability choices and supported implementation paths | [Capability references](../08-reference/capabilities/README.md) and [implementation support](../08-reference/implementation-support.md) |

[Verification strategy](../engineering/verification.md) distinguishes native-model checks, retained
implementation tests and unperformed site acceptance. Use the current
[model-to-implementation workflow](../engineering/implementation-binding.md) when reviewing a change.
