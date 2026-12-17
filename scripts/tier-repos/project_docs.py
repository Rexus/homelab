"""Seed project-owned design records and workflow directories, never replace them."""

import os
from pathlib import Path
from string import Template

TEMPLATES = Path(__file__).parent / "templates"


def owned_template(writer, template, target, legacy=None, **values):
    content = Template((TEMPLATES / template).read_text(encoding="utf-8")).substitute(values)
    if legacy and (writer.root / legacy).is_file():
        link = Path(os.path.relpath(writer.root / legacy, (writer.root / target).parent)).as_posix()
        content += (f"\nPrevious project record: [retained local document]({link}). "
                    "Review and transfer its decisions before adopting this record.\n")
        print(f"Project documentation retained at {legacy}; review the new {target} manually.")
    writer.write(target, content, owned=True, source=TEMPLATES / template)


def workflow_guides(writer, repo, docs, prefix):
    title = repo.replace("-", " ").title()
    owned_template(writer, "project/deployment.md", "docs/deployment/README.md", title=title, docs=docs,
                   checklist=f"../../../{prefix.lower()}-architecture/deployments.md")
    workflows = {
        "development": (
            "Change, review and validation procedures for this repository.",
            [("Change IaC or documentation", "Record ownership, review and test commands", "development/code-layout.md"),
             ("Add a guest or service", "Record the selected owner, inputs and recipe", "development/adding-service.md"),
             ("Trace a failure", "Record the first error and focused regression check", "development/debugging.md"),
             ("Adopt upstream changes", "Record refresh and compatibility checks", "development/generated-repositories.md")],
        ),
        "administration": (
            "Supported maintenance and recovery procedures for the deployed services.",
            [("Maintain services", "Record supported operations, scheduling and rollback", "operations/README.md"),
             ("Recover and verify", "Record backup custodians and restore evidence", "operations/06-resilience/README.md")],
        ),
    }
    for area, (purpose, tasks) in workflows.items():
        rows = "\n".join(f"| {task} | {procedure} | [Guide]({docs}/{reference}) |"
                         for task, procedure, reference in tasks)
        if repo == "tier-0" and area == "administration":
            rows += ("\n| Test security logging | [Project evidence record](logging-evidence.md) | "
                     f"[Fault/restore drill]({docs}/operations/06-resilience/logging-drill.md) |")
        owned_template(writer, "project/workflow.md", f"docs/{area}/README.md",
                       title=title, area_title=area,
                       purpose=purpose, rows=rows)


def repository_guides(writer, repo, prefix, scope):
    selections = {
        "tier-0": (
            "| Hosting | Proxmox with prepared guest VNets on the fabric bridge. Select single host or HA | Templates and Kubernetes roots; host readiness checks |\n"
            "| Identity | Draft: dedicated FreeIPA pair and cluster identity provider | Foundation root; directory health and OIDC checks |\n"
            "| Cryptography | Draft: OpenXPKI infrastructure CA, separate offline clca root and sibling FreeIPA CA; select custody variant | Tier 0 runtime installer and two-phase identity recipe; qualify production policy, custody, enrollment and recovery |"
        ),
        "tier-1": (
            "| Software supply | Select verified RPM/APT repositories, artifacts and DMZ build access | "
            "`intake` root and native installer; qualify source trust, scan policy and published content |\n"
            "| Hosting | Draft: independent three-control-plane cluster; optional worker pools | Kubernetes root and tier-local inventory |\n"
            "| Delivery | Reference: independent Tier 1 Flux reconciliation and Spinnaker application Git promotion | "
            "Select scoped sources, RBAC, secrets and independent recovery through the Stage 7 installation/adoption path |"
        ),
        "tier-2": ("| Traffic | Draft: public edge and ordinary outbound cache in DMZ; separate client subnet | Edge/cache roots and deployment recipes |\n"
                   "| Hosting | Draft: independent workload cluster; development, testing and lab pools when needed | Kubernetes root and tier-local inventory |\n"
                   "| Lab environments | Select isolated Linux VMs or Kubernetes environments | Lab root or cluster manifests; record acceptance checks |"),
        "shared": "| Common automation | Review platform references, sizes and image catalog | Scripts and baseline roles; no inventory or state |",
    }
    repo_prefix = prefix.lower()
    docs = f"../../{repo_prefix}-architecture/docs/auto-docs"
    title = repo.replace("-", " ").title()
    owned_template(writer, "project/repository-index.md", "docs/README.md",
                   title=title, prefix=prefix, repo_prefix=repo_prefix, docs=docs)
    owned_template(writer, "project/repository-design.md", "docs/architecture/README.md",
                   legacy="docs/architecture.md", title=title, prefix=prefix, repo_prefix=repo_prefix,
                   scope=f"This repository owns {scope}.", selections=selections[repo], docs=f"../{docs}")
    workflow_guides(writer, repo, f"../{docs}", prefix)
    if repo == "tier-0":
        owned_template(writer, "project/logging-evidence.md", "docs/administration/logging-evidence.md",
                       docs=f"../{docs}")


def architecture_scaffold(writer, prefix):
    previous_design = next((path for path in ("docs/architecture/README.md", "docs/owned/design/overview.md")
                            if (writer.root / path).is_file()), None)
    for template, target in (
        ("readmes/architecture.md", "README.md"),
        ("project/index.md", "docs/README.md"),
        ("project/deployments.md", "deployments.md"),
    ):
        owned_template(writer, template, target, prefix=prefix, repo_prefix=prefix.lower(),
                       legacy=previous_design if target == "docs/README.md" else None)
    previous_paths = ("naming-conventions.md", "docs/naming-conventions.md")
    previous = next((path for path in previous_paths if (writer.root / path).is_file()), None)
    owned_template(writer, "project/platform-standards.md", "platform-standards.md",
                   legacy=previous, prefix=prefix)
    if any((writer.root / path).exists() for path in ("docs/architecture", "docs/deployment",
                                                    "docs/development", "docs/administration")):
        print("Existing project documents preserved. The compact starter uses docs/README.md "
              "for selections and deployments.md for progress; transfer older checks manually if appropriate.")
