"""Exercise the native issuer selection without touching services, SQL or a live CA."""
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest

import yaml

from tier_repo_test_support import UPSTREAM

ROLE = UPSTREAM / "tier-0/ansible/roles/openxpki"
CONFIG = Path(os.environ.get("PKI_CONFIG_REPOSITORY") or UPSTREAM / ".tmp/openxpki-config-upstream")


def tasks(name):
    return yaml.safe_load((ROLE / "tasks" / (name + ".yml")).read_text())


def task(name, prefix):
    return next(row for row in tasks(name) if row["name"].startswith(prefix))


class ReceiptInstall(unittest.TestCase):
    @unittest.skipUnless(CONFIG.is_dir() and shutil.which("ansible-playbook") and os.name != "nt",
                         "Requires Linux Ansible and the pinned OpenXPKI configuration checkout")
    def test_controller_archive_precedes_any_binding_and_matches_extracted_pins(self):
        selection = task("preflight-inputs", "Select the receipt marker")
        verify = task("preflight-inputs", "Check receipt selection")
        checks = tasks("preflight-inputs")
        self.assertLess(checks.index(verify), checks.index(task("preflight-inputs", "Check any visible")))
        revision = yaml.safe_load((ROLE.parent / "openxpki_bundle/defaults/main.yml").read_text())[
            "openxpki_bundle_revision"]
        schemas = [(f"schemas/{name}.sql", subprocess.check_output(
            ["git", "-C", str(CONFIG), "show", f"{revision}:contrib/sql/mariadb-{name}-schema.sql"], timeout=15))
                   for name in ("backend", "frontend")]
        marker = ("receipt-required", b"v1\n")
        audited = [marker, *schemas]
        with tempfile.TemporaryDirectory(prefix="issuer-archive-") as directory:
            root = Path(directory)
            for name, content in audited:
                (root / name).parent.mkdir(exist_ok=True)
                (root / name).write_bytes(content)
            plays = []
            for label, rows, selected, refused in (
                ("approved", audited, True, False),
                ("legacy", [(name, b"legacy") for name, _ in schemas], False, False),
                ("downgrade", audited, False, True),
                ("missing marker", schemas, True, True),
                ("wrong marker", [(marker[0], b"v1"), *schemas], True, True),
                ("duplicate marker", [*audited, ("./receipt-required", marker[1])], True, True),
                ("missing schema", audited[:-1], True, True),
                ("changed backend", [marker, (schemas[0][0], b"changed"), schemas[1]], True, True),
                ("linked frontend", [marker, schemas[0], (schemas[1][0], None)], True, True),
                ("other archive", audited, True, True),
            ):
                path = root / f"{label}.tar.gz"
                with tarfile.open(path, "w:gz") as archive:
                    for name, content in rows:
                        info = tarfile.TarInfo(name)
                        if content is None:
                            info.type, info.linkname = tarfile.SYMTYPE, "backend.sql"
                        info.size = len(content or b"")
                        archive.addfile(info, io.BytesIO(content or b""))
                digest = hashlib.sha256(path.read_bytes()).hexdigest()
                inputs = dict(openxpki_configuration_src=str(path), openxpki_release_dir=str(root),
                              openxpki_configuration_sha256="0" * 64 if label == "other archive" else digest)
                if selected:
                    inputs["openxpki_audit"] = dict(profile={})
                probe = [selection, verify]
                if refused:
                    probe = [selection, {"ansible.builtin.set_fact": {"refused": False}},
                             {"block": [verify], "rescue": [{"ansible.builtin.set_fact": {"refused": True}}]},
                             {"ansible.builtin.assert": {"that": "refused"}}]
                elif selected:
                    probe.extend(tasks("receipt-marker"))
                plays.append(dict(name=label, hosts="localhost", gather_facts=False, connection="local",
                                  vars=inputs, tasks=probe))
            play = root / "archive.yml"
            play.write_text(yaml.safe_dump(plays, sort_keys=False))
            result = subprocess.run(["ansible-playbook", "-i", "localhost,", str(play)],
                                    cwd=root, text=True, capture_output=True, timeout=90)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("ansible-playbook") and os.name != "nt", "Requires Linux Ansible")
    def test_native_selection_refuses_drift_and_preserves_audited_grants(self):
        profile = dict(classification="audit-required", producer="ca-1", scope="control",
                       endpoints=["https://a.example:443", "https://b.example:443"], stateStore="issuer",
                       qualificationKeySHA256="a" * 64, authorityCAsha256="b" * 64)
        audit = dict(profile=profile)
        base = dict(openxpki_package_versions={"libopenxpki-perl": "3.34.0-1"},
                    openxpki_deployment_id="test", openxpki_configuration_sha256="c" * 64,
                    openxpki_realm="infrastructure", openxpki_data_mount="/srv/issuer",
                    openxpki_database_password="db-only",
                    openxpki_session_password="session", openxpki_session_secret="secret")
        selected = dict(base, openxpki_audit=audit, openxpki_bundle_audit_required=True)
        binding = task("binding", "Define the immutable")
        policy = task("binding", "Bind receipt")
        persisted = task("binding", "Refuse implicit")
        presence = task("preflight-inputs", "Require matching")
        shape = task("preflight-inputs", "Require a complete independent")
        marker = task("receipt-marker", "Require exact")
        app = task("database", "Create separate")
        invoke = task("receipt-verify", "Initialize receipt")["ansible.builtin.command"]["argv"]
        activate = task("activation", "Bind the installed")
        verify = task("preflight", "Verify existing receipt")["vars"]
        with tempfile.TemporaryDirectory(prefix="issuer-receipt-") as directory:
            root = Path(directory)
            policy_path = root / "policy.json"
            (root / "receipt-required").write_bytes(b"v1\n")
            copy = task("receipts", "Install the immutable")["ansible.builtin.copy"]
            inspect = task("receipt-marker", "Inspect")
            recovery = task("activation", "Block activation")
            fresh = dict(openxpki_schema_receipt=dict(stat=dict(exists=False)))
            rerun = dict(openxpki_schema_receipt=dict(stat=dict(exists=True)))
            initialize = task("database", "Install or verify")["vars"]
            identity = app["loop"][0]
            absent = dict(stat=dict(exists=False))
            attempted = dict(stat=dict(exists=True, isreg=True, checksum="a" * 64))
            accepted = [
                presence, shape, binding, policy, task("preflight-inputs", "Select the receipt marker"),
                inspect, marker,
                {"ansible.builtin.copy": {"dest": str(policy_path), "content": copy["content"], "mode": "0600"}},
                {"ansible.builtin.stat": {"path": str(policy_path), "checksum_algorithm": "sha256"},
                 "register": "written"},
                {"ansible.builtin.assert": {"that": "written.stat.checksum == openxpki_binding.receipt_policy_sha256"}},
                {"ansible.builtin.set_fact": {"pinned": "{{ openxpki_binding }}"}},
                {"ansible.builtin.assert": {"that": [
                    "item.priv == '*.*:USAGE'", app["when"],
                    "command[-1] == '--initialize'", "'--identity-dir' not in command", "'--bind' not in command"]},
                 "vars": dict(fresh, **initialize, item=identity, command=invoke)},
                {"ansible.builtin.assert": {"that": [
                    "not (" + app["when"] + ")", "command[-2:] == ['--policy', '/etc/homelab-issuer/policy.json']"]},
                 "vars": dict(rerun, **initialize, item=identity, command=invoke)},
                {"ansible.builtin.assert": {"that": [
                    "command[-2:] == ['--policy', '/etc/homelab-issuer/policy.json']",
                    "not (" + activate["when"] + ")"]},
                 "vars": dict(verify, openxpki_activate_runtime=False, command=invoke)},
                {"ansible.builtin.assert": {"that": [
                    "command[-2:] == ['--identity-dir', '/srv/issuer/identity']",
                    "'--bind' not in command", "'--initialize' not in command", activate["when"],
                    "activation[-3:] == ['--identity-dir', '/srv/issuer/identity', '--bind']",
                    "'--initialize' not in activation"]},
                 "vars": dict(verify, openxpki_activate_runtime=True, command=invoke,
                              openxpki_audit_restore=dict(results=[absent, absent]),
                              activation=activate["ansible.builtin.command"]["argv"])},
                {"ansible.builtin.assert": {"that": [
                    "activation[-2:] == ['--identity-dir', '/srv/issuer/identity']",
                    "'--bind' not in activation", "'--initialize' not in activation"]},
                 "vars": dict(openxpki_activate_runtime=True,
                              openxpki_audit_restore=dict(results=[attempted, attempted]),
                              activation=activate["ansible.builtin.command"]["argv"])},
            ]
            cases = [dict(hosts="localhost", connection="local", gather_facts=False,
                          vars=dict(selected, openxpki_release_dir=str(root)), tasks=accepted)]
            legacy = [presence, shape, binding, policy,
                      {"ansible.builtin.assert": {"that": [
                          "'receipt_policy_sha256' not in openxpki_binding",
                          "item.priv == 'openxpki.*:ALL'", app["when"]]},
                       "vars": dict(rerun, item=identity)}]
            cases.append(dict(hosts="localhost", gather_facts=False, vars=base, tasks=legacy))
            existing = dict(openxpki_binding_stat=dict(stat=dict(exists=True)),
                            openxpki_binding_file=dict(content="{{ pinned | to_json | b64encode }}"))
            incomplete = dict(results=[attempted, absent])
            for name, values, steps in [
                ("partial recovery", dict(selected, openxpki_activate_runtime=True, openxpki_audit_restore=incomplete),
                 [recovery]),
                ("downgrade", dict(base, **existing), [binding, policy, persisted]),
                ("changed policy", dict(selected, **existing, openxpki_audit=dict(profile=dict(profile, scope="other"))),
                 [binding, policy, persisted]),
                ("wrong version", dict(selected, openxpki_package_versions={"libopenxpki-perl": "3.35.0"}), [shape]),
                ("wrong flag", dict(selected, openxpki_bundle_audit_required=False), [presence]),
                ("manual issuer", dict(selected, openxpki_audit=dict(audit, issuer="x" * 24)), [shape]),
                ("manual root", dict(selected, openxpki_audit=dict(audit, root_id="b" * 24)), [shape]),
                ("manual generation", dict(selected, openxpki_audit=dict(audit, issuer="x" * 24, root_id="b" * 24)),
                 [shape]),
                ("unexpected marker", base, [marker]),
                ("malformed marker", dict(selected, openxpki_marker=dict(stat=dict(
                    exists=True, isreg=True, checksum=hashlib.sha256(b"v1").hexdigest()))), [marker]),
                ("absent marker", dict(selected, openxpki_marker=dict(stat=dict(exists=False))), [marker]),
            ]:
                cases.append(dict(name=name, hosts="localhost", gather_facts=False, vars=values, tasks=[
                    {"ansible.builtin.set_fact": dict(refused=False, **{
                        key: value for key, value in values.items() if key == "openxpki_marker"})},
                    {"block": steps, "rescue": [{"ansible.builtin.set_fact": {"refused": True}}]},
                    {"ansible.builtin.assert": {"that": "refused"}},
                ]))
            play = root / "play.yml"
            play.write_text(yaml.safe_dump(cases, sort_keys=False))
            result = subprocess.run(["ansible-playbook", "-i", "localhost,", str(play)],
                                    cwd=root, text=True, capture_output=True, timeout=90)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            expected = json.dumps(dict(audit, realm="infrastructure"), sort_keys=True, separators=(",", ":"))
            self.assertEqual(policy_path.read_bytes(), expected.encode())

    def test_activation_and_recovery_boundaries(self):
        def index(source, prefix):
            return tasks(source).index(task(source, prefix))

        self.assertLess(index("configuration", "Check the extracted"), index("configuration", "Install the receipt"))
        self.assertLess(index("main", "Validate existing signing"), index("main", "Control activation"))
        self.assertLess(index("database", "Install or verify"), index("database", "Record successful"))
        self.assertLess(index("activation", "Block activation"), index("activation", "Bind the installed"))
        self.assertLess(index("activation", "Bind the installed"), index("activation", "Follow audited"))
        self.assertLess(index("activation", "Follow audited"), index("activation", "Apply validated"))
        self.assertLess(index("restore", "Restore the logical"), index("restore", "Refuse recovery of"))
        self.assertLess(index("restore", "Refuse recovery of"), index("restore", "Recover the original"))
        guards = task("restore", "Require the original")["ansible.builtin.assert"]["that"]
        self.assertTrue(any("receipt_policy_sha256" in rule for rule in guards))
        self.assertIn("receipt_policy_sha256", (ROLE / "tasks/backup.yml").read_text())
        self.assertEqual([path.name for path in (ROLE / "tasks").glob("*.yml")
                          if "'--bind'" in path.read_text()], ["activation.yml"])
        socket = (ROLE / "templates/issuer-receipt.socket.j2").read_text()
        service = (ROLE / "templates/issuer-receipt@.service.j2").read_text()
        for value in ("Accept=yes", "SocketGroup=openxpki", "SocketMode=0660", "MaxConnections="):
            self.assertIn(value, socket)
        for value in ("User=issuer-receipt", "PartOf=issuer-receipt.socket", "RuntimeMaxSec=",
                      "StandardInput=socket", "StandardOutput=socket", "ProtectSystem=strict"):
            self.assertIn(value, service)
