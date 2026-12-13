"""Check CNPG count contracts with the real role templates and isolated model receipts."""

from contextlib import redirect_stdout
from copy import deepcopy
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import yaml

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts/skyview"
sys.path.insert(0, str(SCRIPTS))
import check_control_database_counts as gate
from test_control_plan import selection_for_test
from test_tier_control_applications import rendered_releases


def counts_fixture(keycloak_count=3, netbox_count=3):
    receipt, sources, lock = selection_for_test()
    placement = receipt["configurationAssessment"]["placementConsistency"]
    counts = {"identityDatabase": keycloak_count, "inventoryDatabase": netbox_count}
    placement["collectionSizes"].update(counts)
    placement["statefulHostSeparatedMemberCounts"] = counts.copy()
    return receipt, sources, lock


def render_before(overrides=None):
    return {release["name"]: release["before"] for release in rendered_releases(overrides)
            if release["name"] in ("keycloak", "netbox")}


class TestControlDatabaseCounts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rendered = render_before()
        cls.scaled = render_before({"control_applications_database_instances": 5})

    def setUp(self):
        self.documents = deepcopy(self.rendered["keycloak"] + self.rendered["netbox"])
        self.expected = gate.selected_database_counts(*counts_fixture())
        self.keycloak = next(row for row in self.documents if row.get("kind") == "Cluster"
                             and row["metadata"]["namespace"] == "keycloak")
        self.netbox = next(row for row in self.documents if row.get("kind") == "Cluster"
                           and row["metadata"]["namespace"] == "netbox")

    def test_default_role_render_and_scaled_model(self):
        self.assertEqual(gate.checked_render(self.documents, self.expected), self.expected)
        scaled_expected = gate.selected_database_counts(*counts_fixture(5, 5))
        self.assertEqual(gate.checked_render(self.scaled["keycloak"] + self.scaled["netbox"], scaled_expected),
                         scaled_expected)

    def test_real_rendered_override_refused_even_when_role_renders_it(self):
        for overridden, other, model_id in (("keycloak", "netbox", "HL-PRODUCT-IDP-DB"),
                                            ("netbox", "keycloak", "HL-PRODUCT-INVENTORY-DB")):
            with self.subTest(database=overridden), self.assertRaisesRegex(gate.Rejected,
                                                                         f"cnpg-instance-count-mismatch:{model_id}"):
                gate.checked_render(self.scaled[overridden] + self.rendered[other], self.expected)

    def test_missing_cluster_or_wrong_identity_refused(self):
        with self.assertRaisesRegex(gate.Rejected, "missing-rendered-cnpg-cluster:HL-PRODUCT-INVENTORY-DB"):
            gate.checked_render(self.rendered["keycloak"], self.expected)
        self.netbox["metadata"]["namespace"] = "keycloak"
        with self.assertRaisesRegex(gate.Rejected, "missing-rendered-cnpg-cluster:HL-PRODUCT-INVENTORY-DB"):
            gate.checked_render(self.documents, self.expected)

    def test_duplicate_cluster_refused(self):
        with self.assertRaisesRegex(gate.Rejected, "duplicate-rendered-cnpg-cluster:HL-PRODUCT-INVENTORY-DB"):
            gate.checked_render(self.documents + [deepcopy(self.netbox)], self.expected)

    def test_malformed_resource_and_instance_count_refused(self):
        for invalid in (None, "3", True, 3.0, 0, -3):
            with self.subTest(instances=invalid), self.assertRaisesRegex(gate.Rejected, "invalid-cnpg-instance-count"):
                self.keycloak["spec"]["instances"] = invalid
                gate.checked_render(self.documents, self.expected)
        self.keycloak["spec"]["instances"] = self.expected["HL-PRODUCT-IDP-DB"]
        with self.assertRaisesRegex(gate.Rejected, "invalid-manifest-document"):
            gate.checked_render(self.documents + ["unexpected YAML scalar"], self.expected)

    def test_unqualified_native_database_count_refused(self):
        manifest, sources, lock = counts_fixture()
        manifest["configurationAssessment"]["placementConsistency"]["collectionSizes"]["identityDatabase"] = 2
        with self.assertRaisesRegex(gate.Rejected, "invalid-selected-database-count:HL-PRODUCT-IDP-DB"):
            gate.selected_database_counts(manifest, sources, lock)
        with self.assertRaisesRegex(gate.Rejected, "native-selection-stale"):
            gate.selected_database_counts(manifest, {"changed.sysml": "stale"}, lock)

    def test_wrong_version_refused(self):
        self.netbox["apiVersion"] = "postgresql.cnpg.io/v1beta1"
        with self.assertRaisesRegex(gate.Rejected, "unsupported-cnpg-api-version:HL-PRODUCT-INVENTORY-DB"):
            gate.checked_render(self.documents, self.expected)

    def test_manifest_yaml_duplicate_fields_refused(self):
        with self.assertRaisesRegex(gate.Rejected, "invalid-or-duplicate-manifest-key"):
            list(yaml.load_all("spec:\n  instances: 3\n  instances: 5\n", Loader=gate.ManifestLoader))

    def test_cli_render_files_and_redacted_output(self):
        manifest, sources, lock = counts_fixture()
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            rendered_paths = [root / f"{item}-before.yml" for item in ("keycloak", "netbox")]
            for path, product in zip(rendered_paths, ("keycloak", "netbox")):
                path.write_text(yaml.safe_dump_all(self.rendered[product]), encoding="utf-8")
            selection = root / "native-selection.json"
            selection.write_text(json.dumps(manifest), encoding="utf-8")
            (root / "toolchain.lock.json").write_text(json.dumps(lock), encoding="utf-8")
            args = ["--selection", str(selection), "--manifest", *map(str, rendered_paths)]
            printed = io.StringIO()
            with (patch.object(gate, "current_model_sources", return_value=sources),
                  patch.object(gate, "HERE", root), redirect_stdout(printed)):
                self.assertEqual(gate.main(args), 0)
            self.assertEqual(json.loads(printed.getvalue()), {"liveDatabase": "not-checked",
                                                             "renderedCnpg": {"status": "passed", "instances": self.expected}})
            rendered_paths[0].write_text("kind: [PRIVATE-SENTINEL", encoding="utf-8")
            printed = io.StringIO()
            with (patch.object(gate, "current_model_sources", return_value=sources),
                  patch.object(gate, "HERE", root), redirect_stdout(printed)):
                self.assertEqual(gate.main(args), 1)
            self.assertNotIn("PRIVATE-SENTINEL", printed.getvalue())


if __name__ == "__main__":
    unittest.main()
