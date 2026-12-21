"""Offline tests of the selected workflow definitions and their actual Perl socket activity."""
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[1]
ROLES = ROOT / "tier-0/ansible/roles"
ACTIVITY = ROLES / "openxpki/files/Receipt.pm"
CSR = "certificate_signing_request_v2"
CRR = "certificate_revocation_request_v2"
CONFIG = os.environ.get("PKI_CONFIG_REPOSITORY")


@unittest.skipUnless(shutil.which("perl"), "Linux Perl runtime required")
class ReceiptActivity(unittest.TestCase):
    """Stub only the OpenXPKI runtime and redirect the fixed path to a private socket."""

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name)
        self.sock = root / "test.sock"
        original = ACTIVITY.read_text()
        endpoint = "/run/homelab-issuer/receipt.sock"
        self.assertEqual(original.count(endpoint), 1)
        (root / "Receipt.pm").write_text(original.replace(endpoint, str(self.sock)))
        # A synthetic workflow supplies the exact context and activity methods.
        (root / "OpenXPKI.pm").write_text("package OpenXPKI; sub import {} 1;")
        context = root / "OpenXPKI/Server"
        context.mkdir(parents=True)
        (context / "Context.pm").write_text("""
package OpenXPKI::Server::Context;
use Exporter 'import';
our @EXPORT_OK = qw(CTX);
sub CTX { die unless $_[0] eq 'session'; return bless {}, __PACKAGE__; }
sub data { return $_[0]; }
sub pki_realm { return $ARGV[3]; }
1;
""")
        (root / "run.pl").write_text("""
use strict;
use warnings;
require Receipt;
package OpenXPKI::Server::Workflow::Activity::Homelab::Receipt;
sub param { die unless $_[1] eq 'kind'; return $ARGV[0]; }
sub pause { die "paused\\n"; }
package TestWorkflow;
sub type { return $ARGV[1]; }
sub state { return $ARGV[2]; }
sub id { return $ARGV[4] eq '17' ? 17 : $ARGV[4]; }
sub context { return $_[0]; }
sub param { die unless $_[1] eq 'cert_identifier'; return $ARGV[5]; }
my $activity = bless {}, 'OpenXPKI::Server::Workflow::Activity::Homelab::Receipt';
my $workflow = bless {}, 'TestWorkflow';
my $result = eval { $activity->execute($workflow) };
die $@ if $@ && $@ ne "paused\\n";
print $result ? "released" : "paused";
""")
        self.cli = ["perl", "-I", str(root), str(root / "run.pl")]
        self.request = ["issuer.issue", CSR, "CHECK_RECEIPT", "infrastructure", "17", "abc_DEF-123="]

    def test_exact_positive_acknowledgment_only(self):
        with socket.socket(socket.AF_UNIX) as server:
            server.bind(str(self.sock))
            server.listen()
            server.settimeout(4)
            for kind, workflow in (("issuer.issue", CSR), ("issuer.revoke", CRR)):
                for response in (b"", b"pending\n", b"confirmed", b"confirmed\nx", b"confirmed\n"):
                    with self.subTest(kind=kind, response=response):
                        with subprocess.Popen([*self.cli, kind, workflow, *self.request[2:]],
                                              stdout=subprocess.PIPE, stderr=subprocess.PIPE) as process:
                            with server.accept()[0] as peer:
                                peer.settimeout(4)
                                line = peer.makefile("rb").read(512)
                                expected = dict(kind=kind, realm="infrastructure", workflow="17",
                                                identifier=self.request[5])
                                self.assertEqual(line, json.dumps(expected, sort_keys=True,
                                                                  separators=(",", ":")).encode() + b"\n")
                                peer.sendall(response)
                            stdout, stderr = process.communicate(timeout=5)
                        self.assertEqual((process.returncode, stderr), (0, b""))
                        self.assertEqual(stdout, b"released" if response == b"confirmed\n" else b"paused")

    def test_unavailable_or_mismatched_route_stays_at_the_gate(self):
        disconnected = subprocess.run([*self.cli, *self.request], capture_output=True, timeout=5, check=True)
        self.assertEqual(disconnected.stdout, b"paused")
        with socket.socket(socket.AF_UNIX) as server:
            server.bind(str(self.sock))
            server.listen()
            server.setblocking(False)
            for index, value in ((0, "issuer.revoke"), (1, "certificate_enroll"), (2, "PENDING"), (3, "other\n"),
                                 (4, "0"), (4, "017"), (5, "../private"), (5, "a" * 65)):
                fields = self.request.copy()
                fields[index] = value
                with self.subTest(index=index):
                    result = subprocess.run([*self.cli, *fields], capture_output=True, timeout=5, check=True)
                    self.assertEqual((result.stdout, result.stderr), (b"paused", b""))
                    with self.assertRaises(BlockingIOError):
                        server.accept()


@unittest.skipUnless(CONFIG and shutil.which("ansible-playbook"), "Linux Ansible and pinned PKI_CONFIG_REPOSITORY")
class ReceiptWorkflows(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.realm = self.root / "bundle/config.d/realm/infrastructure"
        self.workflows = self.realm / "workflow/def"
        self.upstream = self.root / "upstream/config.d/realm.tpl"
        # Include every definition for alternate-route checks and the native
        # action/menu files consumed by the controller's policy recipe.
        original = Path(CONFIG) / "config.d/realm.tpl"
        for pattern in ("nice.yaml", "workflow/def/*.yaml", "workflow/persister.yaml",
                        "workflow/global/action/nice*.yaml", "workflow/global/action/certificate_unpublish.yaml",
                        "uicontrol/RA Operator/main.yaml", "uicontrol/RA Operator/certaction.yaml",
                        "uicontrol/_default/certaction.yaml"):
            for path in original.glob(pattern):
                copy = self.upstream / path.relative_to(original)
                copy.parent.mkdir(parents=True, exist_ok=True)
                copy.write_bytes(path.read_bytes())
        shutil.copytree(self.upstream, self.realm)
        for name in ("profile/template", "auth", "crl"):
            (self.realm / name).mkdir(parents=True)
        (self.root / "bundle/config.d/system").mkdir()

    def prepare(self, task="policy"):
        play = self.root / "build.yml"
        settings = dict(
            openxpki_bundle_directory=str(self.root), openxpki_bundle_audit_required=True,
            openxpki_bundle_signer_password="temporary", openxpki_bundle_datavault_secret="temporary",
            openxpki_bundle_dns_suffixes=["test.invalid"], receipt_realm=str(self.realm),
        )
        play.write_text(yaml.safe_dump([dict(
            hosts="localhost", connection="local", gather_facts=False, vars=settings,
            tasks=[{"ansible.builtin.include_role": dict(name="openxpki_bundle", tasks_from=task)}],
        )]))
        config = self.root / "ansible.cfg"
        config.write_text("[defaults]\n")
        env = dict(os.environ, ANSIBLE_ROLES_PATH=str(ROLES), ANSIBLE_CONFIG=str(config))
        return subprocess.run(["ansible-playbook", "-i", "localhost,", str(play)], env=env, cwd=self.root,
                              capture_output=True, text=True, timeout=180)

    def read(self, flow):
        return yaml.safe_load((self.workflows / f"{flow}.yaml").read_text())

    def test_reviewed_workflows_gate_every_success_without_reentering_nice(self):
        result = self.prepare()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual((self.root / "bundle/receipt-required").read_bytes(), b"v1\n")
        for flow, kind, approval, final in ((CSR, "issuer.issue", "approve_csr", "ISSUED"),
                                            (CRR, "issuer.revoke", "approve_crr", "SUCCESS")):
            native = self.read(flow)
            self.assertEqual(native["action"][approval]["param"]["check_creator"], 1)
            self.assertEqual(native["condition"]["acl_can_approve"]["param"]["condition2"], "!global_is_creator")
            self.assertEqual(native["condition"]["is_approved"]["param"]["role"], "RA Operator")
            gate = native["action"]["homelab_receipt"]
            self.assertEqual(gate["class"], "OpenXPKI::Server::Workflow::Activity::Homelab::Receipt")
            self.assertEqual(gate["param"]["kind"], kind)
            self.assertEqual(gate["param"]["retry_count"], 10 if flow == CSR else 300)
            self.assertEqual(gate["param"]["retry_interval"], "+0000000005")
            states = native["state"]
            self.assertEqual(states["CHECK_RECEIPT"], dict(autorun=1, action=[f"homelab_receipt > {final}"]))
            edges = []
            for name, state in states.items():
                actions = state.get("action", [])
                for edge in [actions] if isinstance(actions, str) else actions:
                    edges.append((name, edge))
            self.assertEqual([name for name, edge in edges if f"> {final}" in edge], ["CHECK_RECEIPT"])
            self.assertEqual(sum("> CHECK_RECEIPT" in edge for _, edge in edges), 2 if flow == CSR else 3)
            if flow == CSR:
                self.assertEqual(states["ISSUED"]["action"],
                                 ["persist_metadata notify_issued publish_certificate > SUCCESS"])
            else:
                self.assertTrue(states["DISPATCH_REVOKE"]["action"][0].startswith(
                    "global_nice_revoke_certificate global_certificate_unpublish > CHECK_RECEIPT"))
        for flow in ("certificate_enroll", "certificate_bulk_revoke", "certificate_revoke_by_entity"):
            states = self.read(flow)["state"]
            self.assertEqual(set(states), {"INITIAL", "FAILURE"})
            self.assertEqual(states["INITIAL"]["action"], ["global_noop > FAILURE"])
        for name in ("nice_issue_certificate", "nice_renew_certificate"):
            native = yaml.safe_load((self.realm / f"workflow/global/action/{name}.yaml").read_text())
            self.assertTrue({"pause_on_error", "error_key"}.isdisjoint(native["param"]))

        # Exercise the role against the same approved inputs but with another
        # path to success, independently of the repeated-transformation check.
        (self.root / "bundle/receipt-required").unlink()
        for flow, replaced in ((CSR, ["PICKUP_CERTIFICATE"]), (CRR, ["DISPATCH_REVOKE", "PENDING"])):
            original = yaml.safe_load((self.upstream / f"workflow/def/{flow}.yaml").read_text())
            approved = self.read(flow)
            del approved["state"]["CHECK_RECEIPT"], approved["action"]["homelab_receipt"]
            for name in replaced:
                approved["state"][name] = original["state"][name]
            if flow == CSR:
                approved["state"]["PENDING"]["action"].append("global_noop > SUCCESS")
            (self.workflows / f"{flow}.yaml").write_text(yaml.safe_dump(approved))
        refused = self.prepare("receipts")
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn("item.successes", refused.stdout + refused.stderr)
        self.assertFalse((self.root / "bundle/receipt-required").exists())
