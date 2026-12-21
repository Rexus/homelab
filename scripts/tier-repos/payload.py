"""Copy visible repository payloads without including operational inputs or state."""

import json
from pathlib import Path
import re
import sys

import yaml

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "skyview"))
from capacity_projection import published_model

TIERS = ("tier-0", "tier-1", "tier-2")
TERRAFORM_ONLY_DEPLOYMENTS = {
    "tier-0": {"kubernetes", "templates", "ci-auth"},
    "tier-1": {"kubernetes"},
    "tier-2": {"kubernetes"},
}
SHARED_TREES = {
    "config": ("*.json", "platform.tfvars"),
    "ansible/roles": ("*.yml", "*.yaml", "*.j2", "*.py"),
    "ansible/playbooks": ("*.yml",),
    "scripts": ("*.sh", "*.py", "Dockerfile", "*.example"),
    "ci": ("*.example",),
    "templates": ("proxmox-catalog.tfvars",),
}
TIER_TREES = {
    "terraform": ("*.tf", "*.example", ".terraform.lock.hcl"),
    "ansible": ("ansible.cfg", "*requirements.txt", "*.example"),
    "ansible/playbooks": ("*.yml", "*.yaml"),
    "ansible/vars": ("*.yml", "*.yaml"),
    "ansible/roles": ("*.yml", "*.yaml", "*.json", "*.j2", "*.py", "*.hcl", "*.sh", "*.js", "*.cnf", "*.conf",
                      "Dockerfile", "LICENSE", "NOTICE", "LICENSE.txt", "NOTICE.txt", ".gitkeep"),
    "scripts": ("*.sh", "*.py", "Dockerfile", "*.example"),
    "packer": ("*.example", "*.pkr.hcl"),
    "templates": ("*.example", ".gitkeep"),
    "ci": ("*.example",),
    "pipelines": ("*.json", "*.yaml", "*.yml", "*.j2", "*.example", ".gitkeep"),
    "bootstrap": ("*.tf", "*.yaml", ".gitkeep"),
    "clusters": ("*.yaml", "*.yml", "*.json", "*.example", ".gitkeep"),
    "environments": (".gitkeep",),
    "workloads": (".gitkeep", "*.example"),
}
OWNED_TREES = {"bootstrap", "clusters", "environments", "workloads", "ci", "pipelines"}

# These roles can have private inputs, database exports or local builds beside
# their sources. Select files by name without admitting SQL or Go across the kit.
RECEIPT_CLIENT = Path("ansible/roles/audit_receipt/files/audit_receipt.py")
RECEIPT_FILES = {
    "tier-0": {
        "audit_receipt": ("authority/go.mod", "authority/main.go", "authority/etcd.go"),
        "identity_withdrawal": ("keycloak_withdrawal.py", "realm_receipt.py", "realm_receipt.sql"),
        "openxpki": ("Receipt.pm", "issuer_receipt.sql", "issuer_receipt.py", "install_receipt.py",
                     "pkcs11-migration-bundle.py"),
    },
    "shared": {
        "workstation_fido2": ("withdraw_mapping.py", "mapping_receipt.py"),
        "host_elevation": ("elevation_commands.py", "elevation_state.py", "linux_elevation.py",
                           "terminate_session.py", "target_receipt.py"),
    },
}


def checked_source(path):
    if path.is_symlink() or any(parent.is_symlink() for parent in path.parents):
        raise ValueError(f"Source must be a regular kit file: {path}")
    return path


def read_file(path):
    return checked_source(path).read_text(encoding="utf-8")


def tier_setups(upstream, tier):
    root = upstream / tier
    setups = read_file(root / ".deployment-setups").splitlines()
    if not setups or len(set(setups)) != len(setups):
        raise ValueError(f"Expected a nonempty, unique setup list in {tier}/.deployment-setups")
    for setup in setups:
        if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", setup):
            raise ValueError(f"Invalid setup name in {tier}: {setup!r}")
        for relative in (f"terraform/deployments/{setup}/main.tf",
                         f"terraform/deployments/{setup}/terraform.tfvars.example",
                         f"ansible/playbooks/{setup}.yml",
                         f"ansible/group_vars/{setup.replace('-', '_')}.yml.example"):
            if not (root / relative).is_file():
                raise ValueError(f"Missing setup source: {tier}/{relative}")
    roots = {path.parent.name for path in (root / "terraform/deployments").glob("*/main.tf")}
    if roots != set(setups) | TERRAFORM_ONLY_DEPLOYMENTS.get(tier, set()):
        raise ValueError(f"Terraform roots disagree with {tier}/.deployment-setups: {sorted(roots)}")
    return setups


def report_legacy_deployments(writer):
    legacy = [writer.root / "terraform/environments", writer.root / "terraform/talos",
              writer.root / "terraform/deployments/talos",
              writer.root / "terraform/templates"]
    for directory in legacy:
        if any(path.is_file() and (path.suffix in (".tf", ".tfvars")
                                  or path.name.endswith((".tf.json", ".tfvars.json")))
               for path in directory.glob("*" if directory.name != "environments" else "*/*")):
            print(f"Legacy Terraform deployment preserved: {directory}. "
                  "Migrate local inputs and code before running deployment commands; see "
                  "docs/development/generated-repositories.md#terraform-layout-upgrade.")


def validate_layout(upstream):
    """Check ownership where maintainers edit it, before writing any output."""
    shared = upstream / "shared"
    for directory in ("ansible/inventory", "ansible/group_vars", "ansible/host_vars", "terraform"):
        if any(path.is_file() for path in (shared / directory).rglob("*")):
            raise ValueError(f"Shared must not own inventory, deployment inputs, or Terraform: shared/{directory}")
    registered, known_hosts = set(), set()
    for tier in TIERS:
        setups = set(tier_setups(upstream, tier))
        if registered & setups:
            raise ValueError(f"Setups have multiple tier owners: {sorted(registered & setups)}")
        registered.update(setups)
        root = upstream / tier / "ansible"
        inventory = yaml.safe_load(read_file(root / "inventory/hosts.yml.example"))
        groups = inventory["all"]["children"]
        hosts = {host for group in groups.values() for host in (group or {}).get("hosts", {})}
        if known_hosts & hosts:
            raise ValueError(f"Hosts have multiple tier owners: {sorted(known_hosts & hosts)}")
        known_hosts.update(hosts)
        for path in (root / "group_vars").glob("*.example"):
            ips = (yaml.safe_load(read_file(path)) or {}).get("platform_host_ips", {})
            if not set(ips).issubset(hosts):
                raise ValueError(f"Host IPs outside the tier inventory: {path}")


def copy_payload(writer, upstream, name, prefix):
    root = upstream / name
    repo_prefix = prefix.lower()
    if name == "shared":
        model = published_model(upstream)
        writer.write("scripts/capacity-model.json", json.dumps(model, sort_keys=True, separators=(",", ":")) + "\n",
                     source=upstream / "architecture/generated/manifest.json", automation=True)

    def copy(path):
        relative = path.relative_to(root)
        content = read_file(path)
        # The source and generated collections have the same sibling layout.
        content = re.sub(r"(?<=\.\./)shared(?=[/\"'\s]|$)", f"{repo_prefix}-shared", content)
        content = content.replace("check out shared beside", f"check out {repo_prefix}-shared beside")
        content = re.sub(r"<prefix>-(?=tier-[012]\b|shared\b|architecture\b|iac\b)",
                         f"{repo_prefix}-", content)
        # Source comment pointers use the kit root; generated pointers use the owning repository root.
        content = re.sub(
            r"(?m)^[ \t]*#[^\n]*",
            lambda comment: re.sub(r"(?<![\w/.-])docs/(?=(?:conventions|deployment|development|"
                                   r"operations|paths|decisions|reference|engineering)/)",
                                   f"../{repo_prefix}-architecture/docs/auto-docs/", comment[0]),
            content,
        )
        owned = (relative.parts[0] in OWNED_TREES
                 or relative.as_posix() == "templates/proxmox-catalog.tfvars"
                 or relative.as_posix() == "config/platform.tfvars"
                 or relative.name in (".deployment-setups", ".gitkeep"))
        automation = (not owned and not relative.name.endswith(".example") and (
            relative.parts[0] in ("scripts", "terraform", "packer")
            or relative.as_posix().startswith(("ansible/playbooks/", "ansible/roles/", "ansible/vars/"))
            or relative.as_posix() == "ansible/requirements.yml"
            or (relative.parent.as_posix() == "ansible" and relative.name.endswith("requirements.txt"))
        ))
        writer.write(relative.as_posix(), content, executable=path.suffix == ".sh", owned=owned,
                     source=path, automation=automation)

    trees = SHARED_TREES if name == "shared" else TIER_TREES
    receipt_files = RECEIPT_FILES.get(name, {})
    explicit_only = {root / "ansible/roles" / role / "files" for role in receipt_files}
    if name == "shared":
        # A local shadow role must never become another source for the client.
        explicit_only.add(root / "ansible/roles/audit_receipt")
    for directory, patterns in trees.items():
        for path in sorted((root / directory).rglob("*")):
            relative = path.relative_to(root / directory)
            if explicit_only.intersection(path.parents):
                continue
            if any(part.startswith(".") or part == "tests" for part in relative.parts[:-1]):
                continue
            if path.name.startswith(".") and path.name not in (".gitkeep", ".terraform.lock.hcl"):
                continue
            if not path.is_file() or not any(path.match(pattern) for pattern in patterns):
                continue
            if path.name == "override.tf" or path.name.endswith("_override.tf"):
                continue
            copy(path)
    if name in ("shared", "tier-0"):
        # Both consumers use the same bytes. Only Tier 0 owns the authority.
        source = checked_source(upstream / "tier-0" / RECEIPT_CLIENT)
        writer.write(RECEIPT_CLIENT.as_posix(), source.read_bytes(), source=source, automation=True)
    for role, files in receipt_files.items():
        for source in files:
            copy(root / "ansible/roles" / role / "files" / source)
    for relative in (("ansible/requirements.yml",) if name == "shared"
                     else (".deployment-setups", "env.local.example")):
        copy(root / relative)
    if name != "shared" and (root / "ansible/requirements.yml").is_file():
        copy(root / "ansible/requirements.yml")


def report_legacy_shared(writer, upstream):
    candidates = {"scripts/proxmox-templates.sh", "terraform/modules", "packer/templates",
                  "ansible/inventory", "ansible/group_vars", "ansible/host_vars"}
    for tier in TIERS:
        root = upstream / tier
        for tree in ("ansible/playbooks", "ansible/roles"):
            for path in (root / tree).rglob("*"):
                if path.is_file():
                    relative = path.relative_to(root).as_posix()
                    if relative != RECEIPT_CLIENT.as_posix() and not (upstream / "shared" / relative).exists():
                        candidates.add(relative)
    retained = sorted(path for path in candidates if (writer.root / path).exists())
    if retained:
        print("Legacy tier-owned automation preserved in shared. Refresh all repos, review local edits "
              "and owned CI paths before deployment; see docs/development/generated-repositories.md"
              "#automation-ownership-upgrade.")


def report_edge_ownership(writer, tier, registered):
    legacy_roots = ("terraform/deployments/edge", "terraform/deployments/cache")
    old_tier_one = tier == "tier-1" and (
        {"edge", "cache"}.intersection(registered)
        or any((writer.root / path / "main.tf").is_file() for path in legacy_roots)
        or (writer.root / "ansible/playbooks/ingress.yml").is_file()
    )
    missing_tier_two = tier == "tier-2" and not {"edge", "cache"}.issubset(registered)
    if old_tier_one or missing_tier_two:
        print("Edge ownership upgrade: public edge and ordinary cache belong to Tier 2; "
              "private HSM ingress belongs to Tier 0. Existing inventory, registrations, code and state "
              "are preserved. Do not apply the new roots before deliberate migration; see "
              "docs/development/generated-repositories.md#edge-ownership-upgrade.")
