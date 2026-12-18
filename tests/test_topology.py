"""Explicit site topology controls for the native evaluator and private host receipt."""

from contextlib import redirect_stdout
from copy import deepcopy
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from capacity_fixture import selection

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts/skyview"))
import check_topology as tool

NATIVE = sys.platform == "linux" and all(os.environ.get(key) for key in
                                       ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER"))


def site(count, profile="maintenance", *, approved=None):
    selected = selection("hosts")
    selected["hosts"] = [{"nodeName": f"node-{i}", "physicalHostId": f"asset-{i}"} for i in range(count)]
    selected["topology"] = {"profile": profile, "hostCount": count if approved is None else approved}
    return selected


class PrivateTopology(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.source = Path(work.name) / "selection.json"
        self.output = Path(work.name) / "checked.json"

    def test_native_call_uses_both_counts_and_no_private_identifiers(self):
        self.assertEqual(tool.topology_expression(site(5, approved=4)),
                         "PlatformConfiguration::TopologyAllowed(true, 4, 5)")
        self.assertEqual(tool.topology_expression(site(3, "ha")),
                         "PlatformConfiguration::TopologyAllowed(false, 3, 3)")

    def test_invalid_requests_do_not_reach_the_evaluator(self):
        duplicate = site(5)
        duplicate["hosts"][1]["physicalHostId"] = "ASSET-0"
        duplicate_node = site(4)
        duplicate_node["hosts"][1]["nodeName"] = "NODE-0"
        existing = site(4)
        existing["topology"]["native"] = {"passed": True}
        cases = [duplicate, duplicate_node, existing, site(3, "unknown"), site(5, approved=True),
                 site(5, approved="5) or true"), selection("hosts"), selection("cache")]
        with patch.object(tool, "native_assessment") as native:
            for record in cases:
                with self.subTest(topology=record.get("topology")), self.assertRaises(tool.Rejected):
                    self.source.write_text(json.dumps(record))
                    tool.check_topology(self.source, self.output)
            native.assert_not_called()

    def test_duplicate_json_and_overwriting_the_input_are_rejected(self):
        raw = '{"setup":"hosts", "setup":"cache"}'
        self.source.write_text(raw)
        for out in (self.output, self.source):
            with redirect_stdout(io.StringIO()):
                self.assertEqual(tool.main(["--selection", str(self.source), "--output", str(out)]), 1)
            self.assertFalse(self.output.exists())
            self.assertEqual(self.source.read_text(), raw)

    def test_stale_missing_or_failed_assessment_cannot_create_a_receipt(self):
        selected = site(5)
        self.source.write_text(json.dumps(selected))
        baseline = {"modelSourcesSHA256": selected["modelSourcesSHA256"], "oneHostFailureBudget": 1,
                    "hostCount": 3, "topologyMinimums": {"ha": 3, "maintenance": 4}}
        assessment = {"status": "passed", "nativeOutcomes": {"siteTopology": True},
                      "allMaterialToolInputsUnchanged": True, "modelSourcesSHA256": selected["modelSourcesSHA256"]}
        for changed in ({"status": "failed"}, {"nativeOutcomes": {}}, {"nativeOutcomes": {"siteTopology": 1}},
                        {"allMaterialToolInputsUnchanged": False}, {"modelSourcesSHA256": "0" * 64}):
            with self.subTest(changed=changed), patch.object(tool.capacity, "model", return_value=baseline), \
                    patch.object(tool, "native_assessment", return_value=assessment | changed) as native:
                with self.assertRaisesRegex(tool.Rejected, "native-assessment-incomplete-or-stale"):
                    tool.check_topology(self.source, self.output)
                native.assert_called_once()
                self.assertFalse(self.output.exists())

    def test_changed_selection_does_not_receive_a_receipt_for_the_old_inputs(self):
        selected = site(5)
        self.source.write_text(json.dumps(selected))
        baseline = {"modelSourcesSHA256": selected["modelSourcesSHA256"], "oneHostFailureBudget": 1,
                    "hostCount": 3, "topologyMinimums": {"ha": 3, "maintenance": 4}}

        def change_during_assessment(_):
            self.source.write_text(json.dumps(site(4)))
            return {"status": "passed", "nativeOutcomes": {"siteTopology": True},
                    "allMaterialToolInputsUnchanged": True, "modelSourcesSHA256": selected["modelSourcesSHA256"]}

        with patch.object(tool.capacity, "model", return_value=baseline), \
                patch.object(tool, "native_assessment", side_effect=change_during_assessment):
            with self.assertRaisesRegex(tool.Rejected, "selection-changed-during-assessment"):
                tool.check_topology(self.source, self.output)
        self.assertFalse(self.output.exists())


@unittest.skipUnless(NATIVE, "Requires the pinned Linux native evaluator/toolchain/adapter")
class NativeTopology(unittest.TestCase):
    def test_native_population_boundaries_and_larger_selections(self):
        allowed = [site(3, "ha"), site(4), site(5), site(10), site(100)]
        refused = [site(2, "ha"), site(3), site(4, approved=5), site(5, approved=4)]
        checks = {"eligibleSites": " and ".join(tool.topology_expression(s) for s in allowed),
                  "ineligibleSites": " and ".join("not " + tool.topology_expression(s) for s in refused)}
        summary = tool.native_assessment(checks)
        self.assertEqual(summary["status"], "passed", summary.get("nativeOutcomes"))
        for key in checks:
            self.assertIs(summary["nativeOutcomes"][key], True)

    def run_tool(self, selection_data, expected_code):
        with tempfile.TemporaryDirectory() as work:
            source = Path(work) / "selection.json"
            destination = Path(work) / "checked.json"
            source.write_text(json.dumps(selection_data))
            result = subprocess.run([sys.executable, str(tool.__file__), "--selection", str(source),
                                     "--output", str(destination)], capture_output=True, text=True, timeout=500)
            self.assertEqual(result.returncode, expected_code, result.stdout + result.stderr)
            self.assertEqual(json.loads(source.read_text()), selection_data)
            self.assertNotIn("asset-", result.stdout + result.stderr)
            if expected_code:
                self.assertFalse(destination.exists())
                self.assertEqual(json.loads(result.stdout)["reason"], "native-topology-rejected")
                return
            self.assertEqual(destination.stat().st_mode & 0o777, 0o600)
            return json.loads(destination.read_text())

    def test_cli_writes_a_private_five_host_selection_consumable_by_shared(self):
        original = site(5)
        checked = self.run_tool(original, 0)
        baseline = tool.capacity.model()
        tool.capacity.check_selection(checked, baseline)
        expected = deepcopy(original)
        expected["topology"]["native"] = {"predicate": tool.PREDICATE, "passed": True,
                                            "inputSHA256": tool.capacity.topology_digest(original)}
        self.assertEqual(checked, expected)
        checked["hosts"].reverse()
        tool.capacity.check_selection(checked, baseline)
        checked["hosts"][0]["physicalHostId"] = "another-host"
        with self.assertRaisesRegex(tool.Rejected, "unverified-or-stale-topology"):
            tool.capacity.check_selection(checked, baseline)

    def test_cli_cannot_approve_three_hosts_for_maintenance(self):
        self.run_tool(site(3), 1)
