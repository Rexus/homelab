"""Seed project-owned front doors and refresh clearly marked upstream guidance."""

import os
from pathlib import Path
import re
import xml.etree.ElementTree as ET
from documentation_migration import MOVES, compatibility_stub, prune_auto_docs, referenced_manual_aliases
from project_docs import owned_template, repository_guides

AUTO_DOCS = "docs/auto-docs"

# Only these retired software routes need aliases beyond the usual area aliases.
MOVED_SOFTWARE_ROUTES = (
    "README.md", "software-intake.md", "artifact-verification.md", "controllers.md",
    "artifact-supply.md", "development-platform.md", "software-intake/README.md",
)


def compatibility_paths(path):
    areas = {"01-architecture": ("architecture",), "02-conventions": ("conventions",),
             "03-deployment": ("deployment", "02-deployment"),
             "04-development": ("development", "03-development"),
             "05-operations": ("administration", "04-administration"),
             "06-paths": ("paths",), "07-decisions": ("decisions",),
             "08-reference": ("reference",)}
    relative = path.relative_to("docs")
    aliases = [Path(area, *relative.parts[1:]) for area in areas.get(relative.parts[0], ())]
    for route in MOVED_SOFTWARE_ROUTES:
        for area in ("architecture", "01-architecture"):
            old = f"{area}/software/{route}"
            if MOVES[old] == relative.as_posix():
                aliases.append(Path(old))
    # Retired numbered routes are retained only for project records that need them;
    # original area aliases remain available outside the current reading tree.
    for old, current in MOVES.items():
        area = Path(old).parts[0]
        if area in ("01-architecture", "03-deployment", "04-development", "05-operations") and current == relative.as_posix():
            aliases.append(Path(old))
            aliases.extend(Path(legacy, *Path(old).parts[1:]) for legacy in areas[area])
    return list(dict.fromkeys(aliases))


def tier_readme(writer, tier, prefix, setups):
    descriptions = {
        "tier-0": "hardware-facing infrastructure control, all VM template lifecycles, trust systems, and recovery",
        "tier-1": "shared platform services, authoritative software mirrors, and general build runners",
        "tier-2": "public edge ingress, ordinary outbound caches, and application, project, and lab workloads",
    }
    extra_paths = {
        "tier-0": ("- `templates/`, `terraform/deployments/templates/`, and `ci/`: image catalog, publication, and jobs\n"
                   "- `terraform/deployments/kubernetes/`: control-cluster VMs and bootstrap; currently Talos\n"
                   "- `packer/` and `clusters/tier0/`: custom image builds and cluster-service starters"),
        "tier-1": ("- `terraform/deployments/kubernetes/`: platform cluster VMs and bootstrap\n"
                   "- `clusters/tier1/`: bootstrap/platform/application sources; independent Flux plus Spinnaker promotion"),
        "tier-2": ("- `terraform/deployments/kubernetes/` and `clusters/tier2/`: workload cluster and manifests\n"
                   "- `environments/` and `workloads/`: project and workload definitions"),
    }
    repo_prefix = prefix.lower()
    docs = f"../{repo_prefix}-architecture/{AUTO_DOCS}"
    deployments = [
        f"| `{setup}` | [main.tf](terraform/deployments/{setup}/main.tf) "
        f"| [playbook](ansible/playbooks/{setup}.yml) |"
        for setup in setups
    ]
    if tier == "tier-0":
        deployments[:0] = [
            "| `ci-auth` | [main.tf](terraform/deployments/ci-auth/main.tf) "
            "| [Vault CI guide](" + docs + "/03-deployment/stage-09-development/procedures/vault-ci.md) |",
            "| `templates` | [main.tf](terraform/deployments/templates/main.tf) "
            "| [image recipes](templates/proxmox.yml.example) |",
        ]
    deployments.insert(0, "| `kubernetes` | [main.tf](terraform/deployments/kubernetes/main.tf) "
                       "| [machine configuration](terraform/deployments/kubernetes/machines.tf) |")
    prerequisites = (
        "Tier 0 supplies approved VM templates and networks. The commands below are\n"
        "operator-run workflows, not a self-service interface for workload users.\n"
        "For a new tier-owned Kubernetes cluster, initialize its local inputs:\n\n"
        f"Run from **`{repo_prefix}-{tier}/`**.\n\n"
        "```bash\n"
        "bash scripts/kubernetes-cluster.sh init\n"
        "```\n\n"
        f"Follow the [cluster procedure]({docs}/03-deployment/stage-04-kubernetes/procedures/talos-terraform.md)\n"
        "to configure, plan, deploy and verify. Cluster manifests are starters, not installed services.\n"
        f"Review the [delivery roles]({docs}/08-reference/capabilities/10-delivery/02-controllers.md), then record\n"
        f"the [selected implementation]({docs}/08-reference/tier-1-delivery.md) separately.\n"
        "Each tier retains independent reconciliation and recovery authority.\n"
    )
    if tier == "tier-0":
        prerequisites = (
            f"Follow the [capability deployment checklist]({docs}/06-paths/tier-0/README.md#deployment-order).\n"
            f"Verify [foundation prerequisites]({docs}/03-deployment/foundation/README.md) first; "
            "numbered stages add platform capabilities.\n\n"
            f"Prepare [Proxmox hosts]({docs}/03-deployment/foundation/proxmox/README.md#first-deployment-order)\n"
            "first, including optional cluster HA and SDN before important guests.\n\n"
            "For the first installation, create one Linux template manually, then prepare\n"
            f"the [bootstrap execution host]({docs}/03-deployment/foundation/bootstrap/README.md).\n"
            "Its tools, artifact storage, Proxmox CA trust and API credentials must be ready\n"
            "before the publication command below. An accepted privileged workstation is also valid.\n\n"
            "**Templates before VMs.** Initialize the local image catalog:\n\n"
            f"Run from **`{repo_prefix}-tier-0/`**.\n\n"
            "```bash\n"
            "bash scripts/proxmox-templates.sh init\n"
            "```\n\n"
            "Set local images, placement, checksums and protected API access, then complete\n"
            f"[Foundation Steps 4-10]({docs}/03-deployment/foundation/README.md#step-4-configure-the-template-catalog).\n"
            "That route contains adoption/new-publication commands, apply and clone/recovery acceptance\n"
            "before Stage 1. No hosted CI or control cluster is required.\n"
            f"Later changes use [template maintenance]({docs}/05-operations/01-hosting/templates/template-lifecycle.md#local-workflow)\n"
            f"or intentional [boot-disk replacement]({docs}/05-operations/01-hosting/templates/template-disk.md).\n\n"
            f"Accept [Stage 1: software intake]({docs}/03-deployment/stage-01-software-intake/README.md) first,\n"
            "using existing approved supply or the Tier 2 proxy/cache path.\n\n"
            f"Complete [Stage 2: cryptographic trust]({docs}/03-deployment/stage-02-trust/README.md),\n"
            "retaining persistent local journal/audit records and independent recovery custody.\n\n"
            f"Then deploy [Stage 3: protected logging]({docs}/03-deployment/stage-03-logging/README.md), Steps 1-8,\n"
            "outside Kubernetes with this repository's `syslog` setup. The supplied code\n"
            "provisions receiver VMs/disks, prepares storage and certificate requests, and configures\n"
            "the receiver and selected producers after approval. Separate retention recipes configure\n"
            "NAS checkpoints and independent backups; NAS custody and live acceptance remain explicit gates.\n\n"
            "Accept protected forwarding before continuing to the cluster.\n"
            "**Kubernetes control cluster.** Initialize its Tier 0 inputs:\n\n"
            f"Run from `{repo_prefix}-tier-0/`.\n\n"
            "```bash\n"
            "bash scripts/kubernetes-cluster.sh init\n"
            "```\n\n"
            f"Follow the numbered [Stage 4: Kubernetes]({docs}/03-deployment/stage-04-kubernetes/README.md) actions\n"
            "to configure, review and apply nodes and the basic platform in order. The optional\n"
            f"[Talos reference]({docs}/03-deployment/stage-04-kubernetes/procedures/talos-terraform.md) explains\n"
            "the implementation without restarting the installation. The node OS\n"
            "is an implementation choice; other OS installers are not included.\n"
            "Keycloak is a later service in this cluster.\n"
            "FreeIPA runs on two dedicated VMs through\n"
            "the Linux `foundation` setup, outside Kubernetes. The Linux\n"
            "helper does not create the cluster or install Keycloak.\n"
            f"The [externally signed CA flow]({docs}/03-deployment/stage-05-identity/procedures/freeipa.md#external-ca-integration-gate)\n"
            "uses explicit CSR/pause and signed-certificate completion phases; offline signing remains separate.\n"
        )
    elif tier == "tier-1":
        prerequisites += (
            "Fresh Tier 1 selects independent Flux for platform/application reconciliation and Spinnaker\n"
            "for application Git promotion. Existing installations require explicit ownership adoption.\n\n"
            f"After [Delivery]({docs}/03-deployment/stage-07-delivery/README.md) and Observability,\n"
            f"follow [Stage 9: Development platform]({docs}/03-deployment/stage-09-development/README.md).\n"
            "Its native renderer exports GitLab and on-demand Kubernetes job runners for Tier 1 Flux.\n"
            "Stage 9 provisions the dedicated data-service VMs before installing GitLab.\n"
            "The Linux VM quick start below is an alternative.\n"
        )
    owned_template(writer, "readmes/tier.md", "README.md", prefix=prefix, repo_prefix=repo_prefix,
                   tier_title=tier.replace("-", " ").title(), purpose=descriptions[tier],
                   example={"tier-0": "syslog", "tier-2": "cache"}.get(tier, setups[0]),
                   extra_paths=extra_paths[tier],
                   prerequisites=prerequisites, docs=docs, tier=tier,
                   deployments="\n".join(deployments))
    repository_guides(writer, tier, prefix, descriptions[tier])


def shared_readme(writer, prefix):
    owned_template(writer, "readmes/shared.md", "README.md", prefix=prefix,
                   repo_prefix=prefix.lower(), docs=f"../{prefix.lower()}-architecture/{AUTO_DOCS}")
    repository_guides(writer, "shared", prefix, "reusable automation and common platform references")


def copy_documentation(writer, prefix, upstream):
    documents = sorted((upstream / "docs").rglob("*.md"))
    assets = ("08-reference/diagrams/palette.json", "02-conventions/vmid-convention.svg",
              "08-reference/diagrams/render-vmid.cjs",
              "08-reference/diagrams/identity-operations.svg",
              "08-reference/diagrams/protected-logging.svg",
              "08-reference/diagrams/logging-receivers.svg",
              "08-reference/diagrams/logging-sender-routing.svg",
              "08-reference/diagrams/logging-shared-endpoint.svg",
              "08-reference/diagrams/render-protected-logging.cjs", "08-reference/diagrams/lab-ownership.svg",
              "08-reference/diagrams/verified-intake-placement.svg",
              "08-reference/diagrams/secrets-context.svg",
              "08-reference/diagrams/backup-recovery-context.svg",
              "08-reference/diagrams/cryptography-operations.svg",
              "08-reference/diagrams/certificate-authority-operations.svg",
              "08-reference/diagrams/infrastructure-runner-placement.svg",
              "08-reference/diagrams/workload-telemetry-placement.svg",
              "08-reference/diagrams/reference-platform-placement.svg",
              "08-reference/diagrams/hosting-runtime-placement.svg",
              "08-reference/diagrams/boot-integrity-key-protection.svg",
              "08-reference/diagrams/render-boot-protection.cjs",
              "08-reference/diagrams/observability-capabilities.svg",
              "08-reference/diagrams/control-applications-placement.svg",
              "08-reference/diagrams/observability-operations.svg",
              "08-reference/diagrams/availability-cases.svg",
              "08-reference/diagrams/platform-cluster-runtime.svg",
              "08-reference/diagrams/tier1-flux-ownership.svg",
              "08-reference/diagrams/tier1-flux-ownership-760-light.png",
              "08-reference/diagrams/tier1-flux-ownership-760-dark.png",
              "08-reference/diagrams/tier1-flux-ownership-1100-light.png",
              "08-reference/diagrams/tier1-flux-ownership-1100-dark.png",
              "08-reference/diagrams/render-tier1-flux.cjs",
              "08-reference/diagrams/pkcs11-provider-placement.svg",
              "08-reference/diagrams/stage2-trust.svg",
              "08-reference/diagrams/ceremony-environment.svg",
              "08-reference/diagrams/ceremony-live-cycle.svg",
              "08-reference/diagrams/orca-key-custody.svg",
              "08-reference/diagrams/render-trust.cjs",
              "08-reference/diagrams/usb-key-service-context.svg",
              "08-reference/diagrams/signal-pipelines.svg",
              "08-reference/diagrams/kubernetes-platform.svg",
              "08-reference/diagrams/legacy-model/SoftwareIntakeLogicalDesign.svg",
              "08-reference/diagrams/legacy-model/SoftwareIntakeSolutionDesign.svg",
              "08-reference/diagrams/vmid-cutover.svg")
    # Reference model bundles are generated-manual assets, separate from project-owned models.
    model_assets = sorted(path for area in ("architecture", "third-party")
                          for path in (upstream / area).rglob("*") if path.is_file())
    # This is an upstream reference snapshot, never a project-owned editable model.
    model_assets.append(upstream / "AGENTS.md")
    # Model prose follows owners into the collection. Upstream-only tools/tests are inspection snapshots.
    model_text = {}
    reference_assets = set()
    linked_assets = model_assets + documents + [upstream / "docs" / a for a in assets if a.endswith(".svg")]
    for source in linked_assets:
        if source.suffix not in (".md", ".svg"):
            continue
        relative_source = source.relative_to(upstream)
        in_docs = relative_source.parts[0] == "docs"
        target = writer.root / AUTO_DOCS / (Path(*relative_source.parts[1:]) if in_docs else relative_source)

        def relocate_model_href(href):
            path, marker, fragment = href.partition("#")
            if not path or ":" in path:
                return href
            owner = (source.parent / path).resolve()
            # General document links retain the established relocation below. Tests/scripts
            # are inspection assets; diagram links use the same ownership rules as model prose.
            if in_docs and source.suffix == ".md" and not any(
                    owner.is_relative_to(upstream.resolve() / area)
                    for area in ("tests", "scripts", "third-party", "AGENTS.md")):
                return href
            if not owner.is_relative_to(upstream.resolve()) or not owner.exists():
                raise ValueError(f"Missing or escaping model document link: {source}: {href}")
            relative = owner.relative_to(upstream)
            area = relative.parts[0]
            if area in ("architecture", "third-party", "AGENTS.md"):
                destination = writer.root / AUTO_DOCS / relative
            elif area == "README.md":
                destination = writer.root / "README.md"
            elif area == "LICENSE":
                destination = writer.root / AUTO_DOCS / "LICENSE"
            elif area == "docs":
                destination = writer.root / AUTO_DOCS / Path(*relative.parts[1:])
            elif area in ("shared", "tier-0", "tier-1", "tier-2"):
                destination = writer.root.parent / f"{prefix.lower()}-{area}" / Path(*relative.parts[1:])
            elif area in ("tests", "scripts", ".gitlab", ".gitlab-ci.yml") and owner.is_file():
                reference_assets.add(owner)
                destination = writer.root / AUTO_DOCS / "upstream" / relative
            else:
                raise ValueError(f"Unsupported model document owner: {relative}")
            moved = Path(os.path.relpath(destination, target.parent)).as_posix()
            return moved + (marker + fragment if marker else "")

        # Preserve exported SVG bytes (and their manifest hashes) when no link needs relocation.
        # Universal-newline reading would otherwise change CRLF embedded by the pinned renderer.
        content = (source.read_bytes().decode("utf-8") if source.suffix == ".svg"
                   else source.read_text(encoding="utf-8"))
        if source.suffix == ".svg":
            svg = ET.fromstring(content)
            changed = False
            for element in svg.iter():
                if element.tag == "{http://www.w3.org/2000/svg}a":
                    for attribute in ("href", "{http://www.w3.org/1999/xlink}href"):
                        if attribute in element.attrib:
                            old = element.get(attribute)
                            moved = relocate_model_href(old)
                            changed |= old != moved
                            element.set(attribute, moved)
            if changed:
                ET.register_namespace("", "http://www.w3.org/2000/svg")
                content = ET.tostring(svg, encoding="unicode") + "\n"
        else:
            content = re.sub(r"\]\(([^)]+)\)", lambda m: "](" + relocate_model_href(m[1]) + ")", content)
            if source in model_assets:
                heading, _, body = content.partition("\n")
                content = (heading + "\n\n> **UPSTREAM REFERENCE — DO NOT EDIT**\n"
                           "> Generated from the Homelab kit; accepted design changes belong in its owning Git sources.\n\n"
                           + body.lstrip("\n"))
        model_text[source] = content
    current_paths = {f"{AUTO_DOCS}/{path.relative_to(upstream / 'docs').as_posix()}" for path in documents}
    current_paths.update(f"{AUTO_DOCS}/{path.relative_to(upstream).as_posix()}" for path in model_assets)
    current_paths.update(f"{AUTO_DOCS}/upstream/{path.relative_to(upstream).as_posix()}" for path in reference_assets)
    referenced = referenced_manual_aliases(writer, prefix)
    model_paths = {path.relative_to(upstream) for path in model_assets}
    aliases = {path: [alias for alias in compatibility_paths(Path("docs") / path.relative_to(upstream / "docs"))
                       if alias not in model_paths and
                       (alias.parts[0] not in ("01-architecture", "03-deployment", "04-development", "05-operations") or alias in referenced)]
               for path in documents}
    current_paths.update(f"{AUTO_DOCS}/{alias.as_posix()}" for paths in aliases.values() for alias in paths)
    current_paths.update(f"{AUTO_DOCS}/{asset}" for asset in (*assets, "LICENSE"))
    asset_aliases = {asset: [alias for alias in compatibility_paths(Path("docs") / asset)
                              if alias in referenced] for asset in assets}
    current_paths.update(f"{AUTO_DOCS}/{alias.as_posix()}" for aliases_for_asset in asset_aliases.values()
                         for alias in aliases_for_asset)
    prune_auto_docs(writer, current_paths)
    for path in documents:
        content = model_text.get(path, path.read_text(encoding="utf-8"))
        target = f"{AUTO_DOCS}/" + path.relative_to(upstream / "docs").as_posix()

        def relocate(match):
            source = (path.parent / match[0]).resolve().relative_to(upstream)
            parts = source.parts
            if parts[0] in ("architecture", "artifacts"):
                destination = writer.root / AUTO_DOCS / source
                return Path(os.path.relpath(destination, (writer.root / target).parent)).as_posix()
            if parts[0] not in ("shared", "tier-0", "tier-1", "tier-2"):
                return match[0]
            destination = writer.root.parent / f"{prefix.lower()}-{parts[0]}" / Path(*parts[1:])
            return Path(os.path.relpath(destination, (writer.root / target).parent)).as_posix()

        # Preserve local doc links; source files and repository roots move between repos.
        content = re.sub(r"(?<=\]\()(?:\.\./)+(?:shared|tier-[012]|architecture|artifacts)(?:/[^)#]*)?(?=[)#])",
                         relocate, content)
        # Upstream uses generic repository names; copied run/edit contexts name actual folders.
        # A bare <prefix> can describe DNS or another domain concept, so restrict the suffixes.
        content = re.sub(r"<prefix>-(?=tier-[012]\b|shared\b|architecture\b|iac\b)",
                         f"{prefix.lower()}-", content)
        project_docs = Path(os.path.relpath(writer.root / "docs/README.md",
                                           (writer.root / target).parent)).as_posix()
        notice = (
            "> **AUTO-DOCS - DO NOT EDIT**\n"
            "> Updated by `bash scripts/init-tier-repos.sh --refresh` from the upstream kit checkout.\n"
            "> Reuse this collection's `--prefix` and `--root` flags if customized.\n"
            f"> Keep local decisions in [project documentation]({project_docs}) instead.\n"
        )
        if path.is_relative_to(upstream / "docs/03-deployment"):
            checklist = Path(os.path.relpath(writer.root / "deployments.md",
                                            (writer.root / target).parent)).as_posix()
            notice += (f"> After completing this deployment path, update its entry and selected options in the "
                       f"[deployment checklist]({checklist}).\n")
        heading, _, body = content.partition("\n")
        if heading.startswith("# "):
            body = body.lstrip("\n")
            content = f"{heading}\n\n{notice}\n{body}"
        else:
            content = notice + "\n" + content
        preserved_before = writer.counts["preserve"]
        writer.write(target, content, source=path)
        current_path = writer.root / target
        if writer.counts["preserve"] != preserved_before and current_path.is_file():
            # Aliases must target the headings that readers actually see after refresh.
            content = current_path.read_text(encoding="utf-8")
        for alias in aliases[path]:
            alias_target = f"{AUTO_DOCS}/{alias.as_posix()}"
            canonical = Path(os.path.relpath(writer.root / target,
                                             (writer.root / alias_target).parent)).as_posix()
            previous_path = writer.root / alias_target
            if previous_path.is_symlink() or not previous_path.resolve().is_relative_to(writer.root):
                raise ValueError(f"Refusing generated output through symlink: {previous_path}")
            previous = previous_path.read_text(encoding="utf-8") if previous_path.is_file() else ""
            compatibility = compatibility_stub(canonical, content, previous)
            writer.write(alias_target, compatibility, source=path)

    for asset in assets:
        source = upstream / "docs" / asset
        data = model_text.get(source, source.read_bytes())
        writer.write(f"{AUTO_DOCS}/{asset}", data, source=source)
        for alias in asset_aliases[asset]:
            writer.write(f"{AUTO_DOCS}/{alias.as_posix()}", data, source=source)

    for source in model_assets:
        data = model_text[source] if source in model_text else source.read_bytes()
        writer.write(f"{AUTO_DOCS}/{source.relative_to(upstream).as_posix()}", data, source=source)
    for source in sorted(reference_assets):
        writer.write(f"{AUTO_DOCS}/upstream/{source.relative_to(upstream).as_posix()}", source.read_bytes(), source=source)

    legacy = writer.root / "docs/generated/upstream"
    if legacy.exists():
        print(f"Legacy docs preserved at {legacy}; new guidance is in {AUTO_DOCS}/. "
              "Update owned README links and review legacy edits manually.")
