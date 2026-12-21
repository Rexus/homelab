"""Tier-specific code stays with its owner; only common mechanics are shared."""

from contextlib import closing
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import yaml

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM
from generated_files import RepositoryWriter
from payload import TIERS, copy_payload


class AnsibleOwnership(TierRepositoryTestCase):
    @unittest.skipUnless(os.name != "nt" and shutil.which("ansible-inventory"),
                         "Requires native Ansible inventory parsing")
    def test_invalid_inventory_is_fatal_while_valid_hosts_and_local_prechecks_work(self):
        self.generate()
        inventory = self.root / 'inventory.yml'
        for collection, prefix in ((UPSTREAM, ''), (self.root, 'verify-')):
            for tier in TIERS:
                repo = collection / f'{prefix}{tier}'
                env = dict(os.environ, ANSIBLE_CONFIG=str(repo / 'ansible/ansible.cfg'))
                env.pop('ANSIBLE_INVENTORY_ANY_UNPARSED_IS_FAILED', None)
                command = ['ansible-inventory', '--playbook-dir', str(repo / 'ansible'),
                           '-i', str(inventory), '--graph']
                for invalid_hypervisors in ('pve01.example.com', dict(hosts={'ansible_host': 'pve01.example.com'})):
                    groups = dict(hypervisors=invalid_hypervisors,
                                  foundation_logging=dict(hosts={'log-1': {}}))
                    inventory.write_text(yaml.safe_dump(dict(all=dict(children=groups))))
                    invalid = subprocess.run(command, cwd=repo, env=env, capture_output=True, text=True)
                    self.assertNotEqual(invalid.returncode, 0, f'{repo}\n{invalid.stdout}{invalid.stderr}')
                groups['hypervisors'] = dict(hosts={'pve01': dict(ansible_host='pve01.example.com')})
                inventory.write_text(yaml.safe_dump(dict(all=dict(children=groups))))
                valid = subprocess.run(command, cwd=repo, env=env, capture_output=True, text=True)
                self.assertEqual(valid.returncode, 0, f'{repo}\n{valid.stdout}{valid.stderr}')
                self.assertIn('@foundation_logging:', valid.stdout)
                self.assertIn('log-1', valid.stdout)
                local = subprocess.run(['ansible-inventory', '-i', 'localhost,', '--graph'],
                                       cwd=repo, env=env, capture_output=True, text=True)
                self.assertEqual(local.returncode, 0, local.stdout + local.stderr)
                self.assertIn('localhost', local.stdout)

    def test_recipes_use_native_imports_and_reuse_existing_roles(self):
        for tier in TIERS:
            repo = UPSTREAM / tier
            playbooks = repo / "ansible/playbooks"
            for setup in (repo / ".deployment-setups").read_text().splitlines():
                legacy = yaml.safe_load((playbooks / f"{setup}.yml").read_text())
                self.assertEqual(len(legacy), 1)
                deployment = legacy[0]["ansible.builtin.import_playbook"]
                self.assertTrue(deployment.startswith("deployment/"))
                self.assertTrue((playbooks / deployment).is_file())
                self.assertTrue((playbooks / "maintenance" / f"{setup}.yml").is_file())
            for path in playbooks.rglob("*.yml"):
                if "vars" in path.relative_to(playbooks).parts[:-1]:
                    continue
                for play in yaml.safe_load(path.read_text()):
                    target = play.get("ansible.builtin.import_playbook")
                    if target:
                        self.assertTrue((path.parent / target).is_file(), (path, target))
        health = yaml.safe_load((UPSTREAM / "tier-0/ansible/playbooks/maintenance/foundation.yml").read_text())
        for play in health:
            self.assertNotIn("roles", play)
            for task in play["tasks"]:
                for probe in task.get('block', [task]):
                    self.assertFalse(probe["changed_when"])
                    if 'ansible.builtin.command' in probe:
                        self.assertIn(probe["ansible.builtin.command"]["argv"],
                                      [["ipactl", "status"], ["ipa", "ping"]])
                if 'block' in task:
                    self.assertTrue(task['always'])
        cache = yaml.safe_load((UPSTREAM / "tier-2/ansible/playbooks/maintenance/cache.yml").read_text())
        self.assertEqual(cache[0]["roles"], ["cache_proxy"])
        self.assertNotIn("tasks", cache[0])

    def test_identity_authority_is_a_vm_pair_and_broker_is_in_kubernetes(self):
        self.generate()
        for repo in (UPSTREAM / "tier-0", self.root / "verify-tier-0"):
            groups = yaml.safe_load((repo / "ansible/inventory/hosts.yml.example").read_text())["all"]["children"]
            self.assertEqual(set(groups["identity_primary"]["hosts"]), {"idm-1"})
            self.assertEqual(set(groups["identity_replicas"]["hosts"]), {"idm-2"})
            apps = repo / "clusters/tier0/applications"
            resources = yaml.safe_load((apps / "kustomization.yaml").read_text())["resources"]
            self.assertIn("keycloak", resources)
            self.assertNotIn("freeipa", resources)
            self.assertFalse((apps / "freeipa/kustomization.yaml").exists())
            self.assertTrue((apps / "keycloak/kustomization.yaml").is_file())

    def test_only_common_code_is_shared(self):
        self.generate()
        shared = self.root / "verify-shared"
        self.assertEqual({p.name for p in (shared / "ansible/roles").iterdir()},
                         {"baseline", "shared", "log_forwarder", "helm_release", "kubernetes_applications",
                          "cluster_platform", "cluster_security_logging", "host_security", "guest_boot_security",
                          "human_ssh", "workstation_fido2", "workstation_ssh", "host_elevation", "identity_event",
                          "audit_receipt",
                          "postgresql_file_backup", "backup_repository_storage", "data_volume",
                          "flux_payload", "flux_maintenance", "flux_recovery_git"})
        self.assertEqual({p.name for p in (shared / "ansible/playbooks").iterdir()},
                         {"control-node.yml", "site.yml", "reset-known-hosts.yml", "guest-ready.yml",
                          "guest-boot-security.yml", "render-human-ssh.yml", "workstation-fido2.yml", "workstation-ssh.yml",
                          "host-elevation.yml", "identity-event.yml", "software-consumer.yml", "tasks", "vars"})
        tasks = shared / "ansible/playbooks/tasks"
        self.assertEqual({p.name for p in tasks.iterdir()},
                         {"control-node-network-filters.yml", "control-node-python.yml", "control-node-git.yml",
                          "control-node-freeipa-source.yml"})
        self.assertTrue((tasks / "control-node-network-filters.yml").is_file())
        self.assertFalse((shared / "terraform").exists())
        self.assertTrue((shared / "config/guest-sizes.json").is_file())
        for tier in TIERS:
            modules = self.root / f"verify-{tier}/terraform/modules"
            self.assertTrue(all((modules / name / "main.tf").is_file()
                                for name in ("environment_guests", "vm", "lxc")))
        common = yaml.safe_load((shared / "ansible/playbooks/control-node.yml").read_text())[0]
        self.assertIn("tasks/control-node-network-filters.yml",
                      {task.get("ansible.builtin.include_tasks") for task in common["tasks"]})
        catalog = common["vars"]["control_node_base_collection_catalog"]
        expected_roles = {
            "tier-0": {"hsm_proxy_ingress", "immutable_template", "proxmox_host", "proxmox_ha", "proxmox_template_replace",
                       "proxmox_template_disk", "proxmox_template_policy", "proxmox_guest_security",
                       "ceremony_access", "ceremony_image", "ceremony_power", "ceremony_schedule",
                       "hsm_software", "orca_crl_watch", "keycloak_passwordless", "ssh_issuer", "admin_approval",
                       "identity_withdrawal", "audit_receipt",
                       "template_refresh", "vault", "syslog_ng", "openxpki", "openxpki_bundle",
                       "logging_authority", "logging_archive", "logging_backup", "logging_workflow",
                       "logging_credentials", "logging_pki", "infrastructure_runner",
                       "control_applications", "infrastructure_monitoring", "cluster_endpoint",
                       "control_backup", "logging_export", "netbox_audit", "netbox_audit_account",
                       "freeipa_ldap_reader", "hsm_provider", "hsm_remote"},
            "tier-1": {"gitlab_container", "podman_runner", "development_platform", "delivery_platform",
                       "delivery_promotion", "platform_recovery",
                       "observability_platform", "development_data", "software_intake", "observability_vm"},
            "tier-2": {"cache_proxy", "edge_load_balancer", "public_certificates", "public_certificate_schedule",
                       "lab_environment", "workload_telemetry"},
        }
        for tier in TIERS:
            repo = self.root / f"verify-{tier}"
            roles = repo / "ansible/roles"
            self.assertEqual({p.name for p in roles.iterdir()} if roles.exists() else set(), expected_roles[tier])
            entry = repo / "ansible/playbooks/control-node.yml"
            profile = yaml.safe_load(entry.read_text())[0]
            self.assertEqual((entry.parent / profile["ansible.builtin.import_playbook"]).resolve(),
                             shared / "ansible/playbooks/control-node.yml")
            variables = profile["vars"]
            available = set(catalog) | set(variables.get("control_node_collection_catalog", {}))
            for setup in (repo / ".deployment-setups").read_text().splitlines():
                self.assertTrue((repo / f"ansible/playbooks/{setup}.yml").is_file())
                required = variables["control_node_setup_collection_names"][setup]
                if isinstance(required, str):
                    # Conditional Jinja lists must declare every possible collection in the catalog.
                    # The native import check below covers evaluation of the selected branch.
                    required = re.findall(r"['\"]([a-z_]+\.[a-z_]+)['\"]", required)
                self.assertTrue(set(required).issubset(available), (tier, setup))
        self.assertNotIn("freeipa", (shared / "ansible/requirements.yml").read_text())
        self.assertIn("freeipa", (self.root / "verify-tier-0/ansible/requirements.yml").read_text())

    def test_passwordless_generated_ownership(self):
        generated = self.generate("--repo", "shared", "--repo", "tier-0")
        self.assertNotIn("Legacy tier-owned automation preserved in shared", generated.stdout)
        shared = self.root / "verify-shared/ansible"
        tier = self.root / "verify-tier-0/ansible"
        for name, other, role, entry in (
            ("shared", tier, "workstation_fido2", "workstation-fido2.yml"),
            ("tier-0", shared, "keycloak_passwordless", "deployment/identity-passwordless.yml"),
            ("shared", tier, "workstation_ssh", "workstation-ssh.yml"),
            ("tier-0", shared, "ssh_issuer", "deployment/ssh-issuer.yml"),
            ("shared", tier, "host_elevation", "host-elevation.yml"),
            ("shared", tier, "identity_event", "identity-event.yml"),
            ("tier-0", shared, "admin_approval", "deployment/admin-approval.yml"),
            ("tier-0", shared, "audit_receipt", "deployment/audit-receipt.yml"),
            ("tier-0", shared, "identity_withdrawal", "deployment/identity-withdrawal.yml"),
        ):
            owner = self.root / f"verify-{name}/ansible"
            playbook = owner / "playbooks" / entry
            play = yaml.safe_load(playbook.read_text())[-1]
            self.assertIn(role, play["roles"])
            self.assertFalse((other / "playbooks" / entry).exists())
            if role == "audit_receipt":
                projection = other / "roles" / role
                self.assertEqual({p.relative_to(projection).as_posix() for p in projection.rglob("*") if p.is_file()},
                                 {"files/audit_receipt.py"})
            else:
                self.assertFalse((other / "roles" / role).exists())
            source = UPSTREAM / name / "ansible/roles" / role
            self.assertTrue((source / "tasks/main.yml").is_file())
            for path in source.rglob("*"):
                if path.suffix in {".yml", ".yaml", ".j2", ".py", ".txt"} and path.is_file():
                    target = owner / "roles" / role / path.relative_to(source)
                    self.assertEqual(target.read_text(encoding="utf-8"), path.read_text(encoding="utf-8"), target)
        for name in ("go.mod", "main.go", "etcd.go"):
            source = Path("roles/audit_receipt/files/authority") / name
            self.assertEqual((tier / source).read_text(), (UPSTREAM / "tier-0/ansible" / source).read_text())
        for name in ("Receipt.pm", "issuer_receipt.sql", "issuer_receipt.py", "install_receipt.py"):
            source = Path("roles/openxpki/files") / name
            self.assertEqual((tier / source).read_bytes(), (UPSTREAM / "tier-0/ansible" / source).read_bytes())
        for owner, role, files in (
            ("tier-0", "identity_withdrawal", ("keycloak_withdrawal.py", "realm_receipt.py", "realm_receipt.sql")),
            ("shared", "workstation_fido2", ("withdraw_mapping.py", "mapping_receipt.py")),
            ("shared", "host_elevation", ("elevation_commands.py", "elevation_state.py",
                                         "linux_elevation.py", "terminate_session.py", "target_receipt.py")),
        ):
            for name in files:
                relative = Path("ansible/roles") / role / "files" / name
                self.assertEqual((self.root / f"verify-{owner}" / relative).read_bytes(),
                                 (UPSTREAM / owner / relative).read_bytes())
        client = Path("roles/audit_receipt/files/audit_receipt.py")
        self.assertFalse((UPSTREAM / "shared/ansible" / client).exists())
        original = (UPSTREAM / "tier-0/ansible" / client).read_bytes()
        for destination in (shared, tier):
            self.assertEqual((destination / client).read_bytes(), original)
        # A generated workstation has the same receipt wire contract without
        # importing anything from the generated Tier 0 repository.
        workstation = runpy.run_path(str(shared / client))
        event = workstation["terminal"]("1" * 64, "2" * 64, "workstation.withdraw", "withdrawn", "3" * 64)
        self.assertEqual(json.loads(event), dict(version=1, status="committed", kind="workstation.withdraw",
                         decision="withdrawn", operationIdentity="1" * 64, eventIdentity="2" * 64,
                         outcomeIdentity="3" * 64))
        for template in ("auth.j2", "enroll.py.j2"):
            self.assertTrue((shared / "roles/workstation_fido2/templates" / template).is_file())
        for task in ("flow.yml", "enrollment.yml", "client.yml"):
            self.assertTrue((tier / "roles/keycloak_passwordless/tasks" / task).is_file())
        self.assertFalse((shared / "group_vars").exists())
        self.assertFalse((shared / "inventory").exists())
        self.assertTrue((tier / "group_vars/identity_passwordless.yml.example").is_file())
        self.assertFalse((tier / "group_vars/identity_passwordless.yml").exists())
        self.assertTrue((tier / "group_vars/ssh_issuer.yml.example").is_file())
        self.assertFalse((tier / "group_vars/ssh_issuer.yml").exists())
        self.assertNotIn("identity-passwordless", (tier.parent / ".deployment-setups").read_text().splitlines())
        for root in (UPSTREAM / "tier-0/ansible", tier):
            entry = root / "playbooks/deployment/identity-passwordless.yml"
            precheck, binding = yaml.safe_load(entry.read_text())
            self.assertEqual(precheck["ansible.builtin.import_playbook"], "../control-node.yml")
            self.assertEqual(precheck["vars"]["control_node_setup"], "identity-passwordless")
            self.assertIs(precheck["vars"]["control_node_require_terraform"], False)
            settings = yaml.safe_load((root / "playbooks/control-node.yml").read_text())[0]["vars"]
            self.assertEqual(settings["control_node_setup_collection_names"]["identity-passwordless"], [])
            self.assertEqual((binding["hosts"], binding["connection"]), ("localhost", "local"))
            issuer, local = yaml.safe_load((root / "playbooks/deployment/ssh-issuer.yml").read_text())
            self.assertEqual(issuer["ansible.builtin.import_playbook"], "../control-node.yml")
            self.assertEqual(issuer["vars"]["control_node_setup"], "ssh-issuer")
            self.assertIs(issuer["vars"]["control_node_require_terraform"], False)
            self.assertEqual(settings["control_node_setup_collection_names"]["ssh-issuer"], ["ansible.utils"])
            self.assertEqual(local["roles"], ["human_ssh", "ssh_issuer"])
            approval, review = yaml.safe_load((root / "playbooks/deployment/admin-approval.yml").read_text())
            self.assertEqual(approval["vars"]["control_node_setup"], "admin-approval")
            self.assertEqual(settings["control_node_setup_collection_names"]["admin-approval"], [])
            self.assertEqual(review["roles"], ["admin_approval"])
            setup, assess = yaml.safe_load((root / "playbooks/deployment/identity-withdrawal.yml").read_text())
            self.assertEqual(setup["vars"]["control_node_setup"], "identity-withdrawal")
            self.assertEqual(settings["control_node_setup_collection_names"]["identity-withdrawal"], [])
            self.assertEqual((assess["hosts"], assess["connection"]), ("localhost", "local"))
            checker = assess["vars"]["identity_withdrawal_checker"].removeprefix("{{ playbook_dir }}/")
            for name in ("check_identity_withdrawal.py", "check_restoration.py"):
                check = root / "playbooks/deployment" / Path(checker).parent / name
                self.assertEqual(check.read_text(), (UPSTREAM / "shared/scripts" / name).read_text())

    def test_passwordless_payload_excludes_private_inputs(self):
        # Exercise the real copy filter with synthetic private siblings, even in a pristine checkout.
        source = self.parent / "tier-0"
        inputs = source / "ansible/group_vars"
        inputs.mkdir(parents=True)
        (source / ".deployment-setups").write_text("foundation\n")
        (source / "env.local.example").write_text("# public defaults\n")
        (inputs / "identity_passwordless.yml.example").write_text("keycloak_passwordless_action: review\n")
        for name in ("identity_passwordless.yml", "identity_passwordless_secrets.yml", "control_applications.yml",
                     "ssh_issuer.yml"):
            (inputs / name).write_text("synthetic_private_value: withheld\n")
        authority = Path("ansible/roles/audit_receipt/files/authority")
        (source / authority).mkdir(parents=True)
        client = authority.parent / "audit_receipt.py"
        original = b"# ../shared/ must stay byte-identical\r\n"
        (source / client).write_bytes(original)
        (source / client.parent / "private.json").write_text("{}")
        published = {"go.mod", "main.go", "etcd.go"}
        for name in published | {"local.go", "main_test.go", "audit-receipt", "private.json", "client.key"}:
            (source / authority / name).write_text("synthetic fixture\n")
        issuer = Path("ansible/roles/openxpki/files")
        (source / issuer).mkdir(parents=True)
        extensions = {"Receipt.pm", "issuer_receipt.sql", "issuer_receipt.py", "install_receipt.py",
                      "pkcs11-migration-bundle.py"}
        for name in extensions | {"database.sql", "Local.pm", "issuer.pem", "client.key", "policy.json"}:
            (source / issuer / name).write_text("synthetic fixture\n")
        realm = Path("ansible/roles/identity_withdrawal/files")
        mapping = Path("ansible/roles/workstation_fido2/files")
        target = Path("ansible/roles/host_elevation/files")
        shared = self.parent / "shared"
        realm_files = {"keycloak_withdrawal.py", "realm_receipt.py", "realm_receipt.sql"}
        mapping_files = {"withdraw_mapping.py", "mapping_receipt.py"}
        target_files = {"elevation_commands.py", "elevation_state.py", "linux_elevation.py",
                        "terminate_session.py", "target_receipt.py"}
        for directory, files in ((source / realm, realm_files), (shared / mapping, mapping_files),
                                 (shared / target, target_files)):
            directory.mkdir(parents=True)
            for name in files | {"local.py", "database.sql", "authority.json", "policy.yml", "client.key",
                                 "site.example", "private.cnf", "audit.json", "audit_receipt.py",
                                 "elevation.db", "elevation.db-wal", "session-7.json"}:
                (directory / name).write_text("synthetic fixture\n")
        (shared / "ansible/requirements.yml").write_text("---\n")
        (shared / client.parent).mkdir(parents=True)
        (shared / client).write_bytes(b"# unapproved local override\n")
        (shared / "ansible/roles/audit_receipt/tasks").mkdir()
        (shared / "ansible/roles/audit_receipt/tasks/main.yml").write_text("[]\n")
        copy_payload(RepositoryWriter(self.root), self.parent, "tier-0", "verify")
        self.assertEqual({p.name for p in (self.root / "ansible/group_vars").iterdir()},
                         {"identity_passwordless.yml.example"})
        self.assertEqual({p.name for p in (self.root / authority).iterdir()}, published)
        self.assertEqual({p.name for p in (self.root / client.parent).iterdir()}, {"audit_receipt.py", "authority"})
        self.assertEqual((self.root / client).read_bytes(), original)
        self.assertEqual({p.name for p in (self.root / issuer).iterdir()}, extensions)
        self.assertEqual({p.name for p in (self.root / realm).iterdir()}, realm_files)
        # Isolate the source filter from capacity publication for this synthetic
        # tree. The full generation tests use the published native selection.
        output = self.parent / "shared-output"
        with patch("payload.published_model", return_value={}):
            copy_payload(RepositoryWriter(output), self.parent, "shared", "verify")
        self.assertEqual((output / client).read_bytes(), original)
        self.assertEqual({p.name for p in (output / mapping).iterdir()}, mapping_files)
        self.assertEqual({p.name for p in (output / target).iterdir()}, target_files)
        self.assertEqual({p.relative_to(output) for p in (output / client.parent.parent).rglob("*") if p.is_file()},
                         {client})
        self.assertFalse((output / realm).exists())

    @unittest.skipUnless(os.name != "nt" and shutil.which("ansible-playbook") and shutil.which("bash"),
                         "Requires Bash and native Ansible on Linux/WSL")
    def test_passwordless_playbook_syntax(self):
        self.generate("--repo", "shared", "--repo", "tier-0")
        tier = self.root / "verify-tier-0"
        shared = self.root / "verify-shared"
        result = subprocess.run(["bash", "scripts/init-local-files.sh", "--setup", "identity-passwordless"],
                                cwd=tier, capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        inputs = tier / "ansible/group_vars"
        self.assertEqual((inputs / "identity_passwordless.yml").read_bytes(),
                         (inputs / "identity_passwordless.yml.example").read_bytes())
        shutil.copyfile(inputs / "control_applications.yml.example", inputs / "control_applications.yml")
        inventory = self.root / "workstation.yml"
        inventory.write_text("all:\n  children:\n    workstation_fido2_hosts:\n      hosts:\n        localhost: {}\n"
                             "    identity_event_hosts:\n      hosts:\n        localhost: {}\n")
        subprocess.run(["bash", "scripts/init-local-files.sh", "--setup", "ssh-issuer"],
                       cwd=tier, capture_output=True, text=True, timeout=30, check=True)
        self.assertEqual((inputs / "ssh_issuer.yml").read_bytes(), (inputs / "ssh_issuer.yml.example").read_bytes())
        for owner, entry in ((shared, "workstation-fido2.yml"), (tier, "deployment/identity-passwordless.yml"),
                             (shared, "workstation-ssh.yml"), (tier, "deployment/ssh-issuer.yml"),
                             (shared, "host-elevation.yml"), (tier, "deployment/admin-approval.yml"),
                             (tier, "deployment/audit-receipt.yml"),
                             (shared, "identity-event.yml"), (tier, "deployment/identity-withdrawal.yml")):
            env = os.environ.copy()
            if owner == shared:
                env.pop("ANSIBLE_CONFIG", None)
                env["ANSIBLE_ROLES_PATH"] = str(shared / "ansible/roles")
                arguments = ["-i", str(inventory)]
            else:
                env["ANSIBLE_CONFIG"] = str(tier / "ansible/ansible.cfg")
                env.pop("ANSIBLE_ROLES_PATH", None)
                arguments = ["-i", "localhost,"]
                if entry not in ("deployment/admin-approval.yml", "deployment/identity-withdrawal.yml",
                                 "deployment/audit-receipt.yml"):
                    arguments.extend(["-e", "@ansible/group_vars/identity_passwordless.yml"])
                if entry == "deployment/ssh-issuer.yml":
                    arguments.extend(["-e", "@ansible/group_vars/ssh_issuer.yml"])
            result = subprocess.run(
                ["ansible-playbook", "--syntax-check", *arguments, f"ansible/playbooks/{entry}"],
                cwd=owner, env=env, capture_output=True, text=True, timeout=60,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipUnless(os.name != "nt" and shutil.which("ansible-playbook"), "Linux Ansible required")
    def test_generated_target_review(self):
        # A Shared-only checkout must render the audited profile without access to Tier 0.
        self.generate("--repo", "shared")
        shared = self.root / "verify-shared"
        profile = dict(classification="audit-required", producer="target", scope="control",
                       endpoints=["https://a.example.test:443", "https://b.example.test:443"],
                       stateStore="target-1", qualificationKeySHA256="a" * 64, authorityCAsha256="b" * 64)
        policy = self.root / "policy.json"
        policy.write_text(json.dumps(dict(host_elevation_admins=["samplea_adm"], host_elevation_audit=profile)))
        # Ansible creates a Unix socket under TMPDIR. Keep its path independent of the checkout depth.
        review_root = tempfile.TemporaryDirectory()
        self.addCleanup(review_root.cleanup)
        env = dict(os.environ, ANSIBLE_ROLES_PATH=str(shared / "ansible/roles"), TMPDIR=review_root.name)
        env.pop("ANSIBLE_CONFIG", None)
        review = subprocess.run(
            ["ansible-playbook", "-i", "localhost,", "ansible/playbooks/host-elevation.yml", "-e", "@" + str(policy)],
            cwd=shared, env=env, capture_output=True, text=True, timeout=90,
        )
        self.assertEqual(review.returncode, 0, review.stdout + review.stderr)
        candidate, = Path(review_root.name).glob("homelab-elevation.*")
        self.assertEqual(json.loads((candidate / "audit.json").read_text()), profile)
        self.assertEqual((candidate / "audit.json").stat().st_mode & 0o777, 0o600)
        client = shared / "ansible/roles/audit_receipt/files/audit_receipt.py"
        self.assertEqual((candidate / "audit_receipt.py").read_bytes(), client.read_bytes())
        for helper in ("elevation_state", "elevation_commands", "linux_elevation",
                       "target_receipt", "terminate_session"):
            source = shared / f"ansible/roles/host_elevation/files/{helper}.py"
            self.assertEqual((candidate / source.name).read_bytes(), source.read_bytes())

        # Pin that exact candidate in an empty, disposable target registry. No system PAM or sudo changes.
        state = self.root / "private-target"
        state.mkdir(mode=0o700)
        shutil.copyfile(candidate / "audit.json", state / "audit.json")
        (state / "audit.json").chmod(0o600)
        subprocess.run([sys.executable, "-EBs", str(candidate / "elevation_state.py"), "--home", str(state), "init"],
                       cwd=candidate, check=True, timeout=15)
        receipt = runpy.run_path(str(candidate / "audit_receipt.py"))
        with closing(sqlite3.connect(state / "elevation.db")) as db:
            self.assertEqual(db.execute("SELECT profile_hash FROM audit_selection").fetchall(),
                             [(receipt["digest"](receipt["canonical"](profile)),)])
            self.assertEqual(db.execute("SELECT COUNT(*) FROM audit_outbox").fetchone(), (0,))

    def test_refresh_preserves_retired_shared_code_and_reports_upgrade(self):
        self.generate()
        retained = {
            "verify-shared/ansible/playbooks/foundation.yml": "# Local foundation changes\n",
            "verify-shared/scripts/proxmox-templates.sh": "# Previous publisher\n",
            "verify-shared/terraform/modules/vm/main.tf": "# Local legacy VM changes\n",
            "verify-shared/ansible/inventory/hosts.yml": "# Legacy live inventory\n",
            "verify-tier-0/ansible/roles/vault/tasks/main.yml": "# Local role changes\n",
        }
        for relative, content in retained.items():
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        result = self.generate("--refresh", "--code-conflicts", "preserve")
        self.assertIn("Legacy tier-owned automation preserved in shared", result.stdout)
        for relative, content in retained.items():
            self.assertEqual((self.root / relative).read_text(), content)
        self.assertTrue((self.root / "verify-tier-0/scripts/proxmox-templates.sh").is_file())

    @unittest.skipUnless(os.name != "nt" and shutil.which("ansible-playbook"),
                         "Requires Ansible on Linux/WSL")
    def test_native_import_resolves_tier_collection_requirements(self):
        self.generate()
        common_path = self.root / "verify-shared/ansible/playbooks/control-node.yml"
        common = yaml.safe_load(common_path.read_text())
        # Exercise the real import and filters without installing packages or contacting hosts.
        resolution_tasks = {
            "Validate collection preparation mode",
            "Validate selected setup precheck mapping",
            "Resolve required collections for selected setup",
        }
        selected_tasks = [task for task in common[0]["tasks"] if task["name"] in resolution_tasks]
        self.assertEqual({task["name"] for task in selected_tasks}, resolution_tasks)
        common[0]["tasks"] = selected_tasks + [{
            "name": "Check resolved collection names",
            "ansible.builtin.assert": {"that": [
                "control_node_required_collections | map(attribute='name') | sort == expected_collections | sort"
            ]},
        }]
        common_path.write_text(yaml.safe_dump(common))
        for tier, setup, expected in (
            ("tier-0", "foundation", ["community.general", "ansible.posix", "freeipa.ansible_freeipa", "ansible.mariadb", "community.crypto"]),
            ("tier-0", "template-refresh", []),
            ("tier-0", "syslog", ["community.general", "ansible.posix", "community.crypto"]),
            ("tier-1", "development", ["community.general", "ansible.posix"]),
            ("tier-2", "edge", ["community.general", "ansible.posix", "community.crypto"]),
            ("tier-2", "lab", ["community.general", "ansible.posix"]),
        ):
            repo = self.root / f"verify-{tier}"
            result = subprocess.run(
                ["ansible-playbook", "-i", "localhost,", "ansible/playbooks/control-node.yml", "-e",
                 json.dumps({"control_node_setup": setup, "expected_collections": expected})],
                cwd=repo, env=dict(os.environ, ANSIBLE_CONFIG=str(repo / "ansible/ansible.cfg")),
                capture_output=True, text=True,
            )
            self.assertEqual(result.returncode, 0, f"{tier}/{setup}\n{result.stdout}{result.stderr}")

    @unittest.skipUnless(os.name != "nt" and shutil.which("ansible-playbook"),
                         "Requires Ansible on Linux/WSL")
    def test_source_and_generated_playbooks_resolve_roles_without_running_hosts(self):
        self.generate()
        for collection, prefix in ((UPSTREAM, ""), (self.root, "verify-")):
            for tier in TIERS:
                repo = collection / f"{prefix}{tier}"
                env = dict(os.environ, ANSIBLE_CONFIG=str(repo / "ansible/ansible.cfg"))
                env.pop("ANSIBLE_ROLES_PATH", None)
                inventory = self.root / f"{prefix}{tier}-inventory.yml"
                shutil.copyfile(repo / "ansible/inventory/hosts.yml.example", inventory)
                for playbook in (repo / "ansible/playbooks").rglob("*.yml"):
                    if "vars" in playbook.relative_to(repo / "ansible/playbooks").parts[:-1]:
                        continue
                    result = subprocess.run(
                        ["ansible-playbook", "--syntax-check", "-i", str(inventory), str(playbook)],
                        cwd=repo, env=env, capture_output=True, text=True,
                    )
                    self.assertEqual(result.returncode, 0, f"{playbook}\n{result.stdout}{result.stderr}")
                if tier == "tier-0":
                    baseline = collection / f"{prefix}shared/ansible/playbooks/site.yml"
                    result = subprocess.run(
                        ["ansible-playbook", "--list-hosts", "-i", str(inventory), str(baseline)],
                        cwd=repo, env=env, capture_output=True, text=True,
                    )
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertIn("idm-1", result.stdout)
                    self.assertNotIn("k8ctl-", result.stdout)
                    self.assertNotIn("k8node-", result.stdout)


if __name__ == "__main__":
    unittest.main()
