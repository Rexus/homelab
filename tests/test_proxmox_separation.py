"""Offline placement evidence for one service group without any consumer-specific inventory."""

from contextlib import redirect_stdout
from datetime import datetime, timedelta, timezone
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
import check_proxmox_separation as gate


class ProxmoxSeparation(unittest.TestCase):
    def setUp(self):
        now = datetime.now(timezone.utc)
        self.planned = now - timedelta(minutes=5)
        self.members = [{"vmid": 631, "node": "pve-a"}, {"vmid": 632, "node": "pve-b"}]
        self.rule = {"rule": "directory-separate", "type": "resource-affinity", "affinity": "negative",
                     "disable": False, "effective": True, "resources": ["vm:632", "vm:631"]}
        self.ha = {
            "observedAt": now.isoformat(), "quorate": True, "crm": "active", "fencing": "armed",
            "resources": [
                {"sid": "vm:631", "node": "pve-a", "state": "started", "status": "started"},
                {"sid": "vm:632", "node": "pve-c", "state": "started", "status": "started"},
            ],
            "rules": [self.rule],
        }
        self.receipt = {
            "observedAt": now.isoformat(), "planSHA256": "a" * 64, "bindingSHA256": "b" * 64,
            "proxmox": [
                {"vmid": 632, "node": "pve-c", "template": False, "type": "qemu", "status": "running"},
                {"vmid": 631, "node": "pve-a", "template": False, "type": "qemu", "status": "running"},
            ],
            "hosts": [{"nodeName": "pve-a", "physicalHostId": "asset-01"},
                      {"nodeName": "pve-c", "physicalHostId": "asset-03"}],
            "ha": self.ha,
        }

    def observe(self, claim="redundant"):
        return gate.check_observation(self.receipt, self.members, claim, "a" * 64, "b" * 64, self.planned, 90)

    def test_explicit_claim_controls_group_size_and_standalone_has_no_separation_claim(self):
        with self.assertRaises(gate.Rejected):
            gate.check_plan(self.members, "standalone")
        self.members.pop()
        self.receipt["proxmox"].pop(0)
        del self.receipt["ha"], self.receipt["hosts"]
        self.assertEqual(self.observe("standalone")["separation"], "not-applicable")
        for claim in ("ha", "redundant", None, "unknown"):
            with self.subTest(claim=claim), self.assertRaises(gate.Rejected):
                self.observe(claim)

    def test_complete_plan_needs_known_distinct_placements(self):
        for row in ({"vmid": 631, "node": "pve-z"}, {"vmid": 633, "node": "PVE-B"},
                    {"vmid": True, "node": "pve-z"}, {"vmid": 633, "node": None}):
            with self.subTest(row=row), self.assertRaises(gate.Rejected):
                gate.check_plan(self.members + [row], "ha")
        self.members.append({"vmid": 633, "node": "pve-c"})
        self.assertEqual(len(gate.check_plan(self.members, "ha")), 3)
        with self.assertRaisesRegex(gate.Rejected, "population"):
            self.observe("ha")

    def test_both_claims_require_current_mapped_hosts_and_every_selected_vm(self):
        for claim in ("redundant", "ha"):
            self.assertEqual(self.observe(claim),
                             {"runningGuests": 2, "separation": "observed", "differentNodeFromPlan": 1})
            for record, edit in (
                (self.receipt["hosts"][1], {"physicalHostId": "ASSET-01"}),
                (self.receipt["proxmox"][0], {"node": "pve-a"}),
                (self.receipt["proxmox"][0], {"vmid": 631}),
                (self.receipt["proxmox"][0], {"type": "lxc"}),
                (self.receipt["proxmox"][0], {"status": "stopped"}),
                (self.ha["resources"][1], {"node": "pve-b"}),
                (self.ha["resources"][0], {"state": "ignored"}),
                (self.ha, {"fencing": "standby"}),
                (self.ha, {"rules": [self.rule, dict(self.rule, affinity="positive")]}),
                (self.rule, {"effective": False}),
                (self.rule, {"affinity": "positive"}),
                (self.rule, {"resources": ["vm:631"]}),
            ):
                with self.subTest(claim=claim, edit=edit), patch.dict(record, edit), self.assertRaises(gate.Rejected):
                    self.observe(claim)

    def test_evidence_must_match_the_selection_and_both_freshness_windows(self):
        for field in ("planSHA256", "bindingSHA256"):
            with patch.dict(self.receipt, {field: "c" * 64}), self.assertRaisesRegex(gate.Rejected, "mismatch"):
                self.observe()
        for source in (self.receipt, self.ha):
            for instant in (self.planned, datetime.now(timezone.utc) + timedelta(days=1)):
                with patch.dict(source, observedAt=instant.isoformat()), self.assertRaisesRegex(gate.Rejected, "window"):
                    self.observe()

    def test_cli_separates_plan_and_observation_and_keeps_private_values_out_of_reports(self):
        with tempfile.TemporaryDirectory() as work:
            selection, receipt = Path(work) / "selection.json", Path(work) / "observation.json"
            args = ["--selection", str(selection), "--claim", "ha"]

            def run(expected):
                with redirect_stdout(io.StringIO()) as output:
                    self.assertEqual(gate.main(args), expected)
                for private in ("asset-", "pve-", "directory-separate", "SENTINEL"):
                    self.assertNotIn(private, output.getvalue())
                return json.loads(output.getvalue())

            selection.write_text(json.dumps({"plannedAt": self.planned.isoformat(), "planSHA256": "a" * 64,
                                             "bindingSHA256": "b" * 64, "members": self.members}))
            self.assertEqual(run(0)["observation"]["status"], "not-checked")
            receipt.write_text(json.dumps(self.receipt))
            args += ["--observation", str(receipt)]
            self.assertEqual(run(1)["observation"]["status"], "failed")
            args += ["--max-observation-age", "90"]
            self.assertEqual(run(0)["observation"]["separation"], "observed")
            receipt.write_text('{"SENTINEL": 1, "SENTINEL": 2}')
            self.assertEqual(run(1)["observation"]["reason"], "duplicate-field")
            selection.write_text("SENTINEL")
            self.assertEqual(run(1)["plan"]["status"], "failed")


if __name__ == "__main__":
    unittest.main()
