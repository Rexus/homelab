# Documentation

The native SysML v2 foundation describes a bounded part of the intended system and publishes its
current system views. Retained capability chapters explain the broader implementation kit and its
alternatives. Their existence does not establish complete model coverage or a deployed system.

Deployment supplies staged procedures, development changes the implementation, and operations
maintains selected running services. Use the same capability names to follow a subject across those
guides, then review its actual model and evidence coverage before claiming design agreement.

| Intent | Start here | Contains |
| --- | --- | --- |
| Understand the design | [Authoritative architecture](../architecture/README.md) | Native SysML v2 foundation and generated system views |
| Follow the engineering process | [Systems engineering management plan](engineering/methodology.md#engineering-plan) | How the system model, guides, IaC and verification fit together |
| Change a native model | [Modeling conventions](engineering/conventions.md) | Typed semantics, naming, viewpoints and review rules |
| Look up a capability implementation | [Capability references](reference/capabilities/README.md) | Existing implementation choices, interfaces and deployment variants |
| Choose names, IDs and network allocations | [Conventions](conventions/README.md) | Names, tags, VMID ranges and zone/VNet examples |
| Build the platform | [Deployment](deployment/README.md) | Foundation prerequisites and numbered capability stages, including software intake and Kubernetes |
| Change the code | [Development](development/README.md) | Visual repository/code maps, extension examples, debugging and focused checks |
| Operate the platform | [Operations](operations/README.md) | Maintenance, backups, recovery and secret handling |
| Work from one repository | [Repository paths](paths/README.md) | Short Tier 0, Tier 1, Tier 2 and shared checklists |
| Understand a decision | [Decision log](decisions/README.md) | Rationale, consequences and review triggers |
| Look up an input or command | [Reference](reference/README.md) | Naming, catalogs, input contracts and CLI options |

## Read command examples

`<prefix>` means the generated repository folder prefix selected with `--prefix`;
the default is `homelab`, giving the default Tier 0 folder `homelab-tier-0/`.
It is separate from host/DNS naming choices. Other `<...>` values mark deployment-specific inputs.
Generated auto-docs resolve repository markers to the selected collection prefix;
replace remaining `<...>` inputs before executing an example.

The text above a command or configuration block names its working repository or machine in **bold**.
Commands use paths relative to that context; absolute repository prefixes and `git -C` are unnecessary.
Keep absolute paths where a tool or configuration input requires them.
File paths and variables use inline code, such as `config/platform.tfvars` and
`default_platform_node_name`. Edit instructions stay above the block or in a short file list;
command blocks contain the commands to copy. Fences name the actual language: `bash`, `yaml`,
`hcl` or `dotenv`; `text` is for plain output and file trees.
Keep comments only when they explain the code itself. Separate logical comment/command groups
with blank lines, and indent wrapped comment text consistently.
See the [repository map](deployment/README.md#repository-locations) for ownership.

## Start here

Find the same capability across design, installation and operations in the
[capability index](paths/capabilities.md).

For installation, start with [foundation prerequisites](deployment/foundation/README.md), then follow
the [numbered capability stages](deployment/README.md#deployment-stages). Each guide links its design
and reference details at the point they are needed.

For a design review, follow this reading order:

1. Read the [SysML architecture foundation](../architecture/README.md) for the modeled boundary,
   current scope and generated system views. Apply the [engineering profile](engineering/methodology.md).
2. Read [responsibilities and service boundaries](reference/capabilities/02-organization/README.md)
   before assigning administrative authority or choosing shared/isolated services.
3. Open the [capability](reference/capabilities/README.md#capabilities) needed for the next design choice.
   Its design explains communication, alternatives and failure/recovery consequences;
   the [integrated reference](reference/capabilities/03-reference-platform.md) places the selected components.
   Use [background and principles](reference/capabilities/01-background/README.md) when comparing platform models.
4. Record selected design in the generated architecture repository's `docs/README.md`;
   complete `platform-standards.md` for local standards and use `deployments.md` for completion checks.
5. Follow the [deployment stages](deployment/README.md), using verified
   existing services wherever they satisfy the prerequisites.

Deployment guides name the working repository; the
[repository map](deployment/README.md#repository-locations) connects Tier 0/1/2
and Shared to generated checkouts and source directories.

The architecture repository's `docs/auto-docs/` is the complete maintained manual.
Its initial local documents are the platform design/navigation record, `deployments.md`
completion checklist and platform standards worksheet. After a successful installation,
check the matching deployment and options in `<prefix>-architecture/deployments.md`;
keep acceptance evidence separate. Tier/Shared repositories retain their code-specific records;
extra site design/runbooks are added only when needed.

Architecture defines the result and its boundaries. Deployment realizes it;
development changes its implementation; operations maintains its guarantees.
All views follow the [diagram conventions](development/diagrams.md#abstraction-and-implementation):
architecture names capabilities; deployment names the selected instances and links their IaC.

<a id="recommended-path"></a>
<a id="architecture-and-design"></a>
<a id="deployment-guides"></a>
<a id="development-guides"></a>
<a id="administration-guides"></a>
<a id="reference-and-decisions"></a>
<a id="reader-paths"></a>
<a id="path-guides"></a>
<a id="platform-guides"></a>
<a id="security-and-hardening"></a>
