"""Verify that the local checkout keeps the published layout and any workbench edits."""

import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
import local_views


class LocalViews(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        base = Path(work.name)
        self.root = base / "model"
        self.source = self.root / "platform" / "Guest.sysml"
        self.source.parent.mkdir(parents=True)
        self.source.write_bytes(b"package Platform {}\n")
        self.layout = base / "SelectedGuests.views.json"
        self.target = self.source.with_name(".Guest.views.json")
        self.record = base / "tmp" / "local-views.json"
        self.inputs = {name: (self.source, self.layout) for name in ("source", "clone")}
        self.select("Original")

    def select(self, title):
        views = [{"id": name, "title": title} for name in self.inputs]
        self.layout.write_bytes(json.dumps({"views": views}).encode())

    def refresh(self, check=False):
        return local_views.refresh(self.inputs, self.root, self.record, check)

    def test_prepare_and_check_use_one_adjacent_file_and_preserve_the_source(self):
        with self.assertRaisesRegex(ValueError, "Missing or outdated"):
            self.refresh(check=True)
        self.assertFalse(self.record.exists())
        self.assertFalse(self.target.exists())
        self.assertEqual(self.refresh(), (1, 1))
        self.assertEqual(self.refresh(check=True), (1, 0))
        self.assertEqual(self.refresh(), (1, 0))
        self.select("Revised")
        with self.assertRaisesRegex(ValueError, "Missing or outdated"):
            self.refresh(check=True)
        self.assertIn(b"Original", self.target.read_bytes())
        self.assertEqual(self.refresh(), (1, 1))
        self.assertEqual(self.target.read_bytes(), self.layout.read_bytes())
        self.assertEqual(self.source.read_bytes(), b"package Platform {}\n")

    def test_workbench_edits_are_preserved_until_reconciled(self):
        self.refresh()
        self.select("Editor")
        self.target.write_bytes(self.layout.read_bytes())
        self.select("Upstream")
        for check in (False, True):
            with self.assertRaisesRegex(ValueError, "Local edits preserved"):
                self.refresh(check)
            self.assertIn(b"Editor", self.target.read_bytes())
            self.assertIn(b"Upstream", self.layout.read_bytes())
        self.layout.write_bytes(self.target.read_bytes())
        self.assertEqual(self.refresh(), (1, 0))
        self.select("Next")
        self.assertEqual(self.refresh(), (1, 1))

    def test_existing_work_and_unregistered_views_are_not_hidden(self):
        existing = self.source.with_suffix(".views.json")
        existing.write_bytes(b"legacy")
        with self.assertRaisesRegex(ValueError, "Reconcile existing"):
            self.refresh()
        self.assertFalse(self.target.exists())
        existing.rename(self.target)
        with self.assertRaisesRegex(ValueError, "Local edits preserved"):
            self.refresh()
        self.assertEqual(self.target.read_bytes(), b"legacy")
        self.layout.write_bytes(b'{"views": []}')
        with self.assertRaisesRegex(ValueError, "registry"):
            self.refresh()

    def test_save_during_refresh_is_detected(self):
        self.refresh()
        expected = self.target.read_bytes()
        self.target.write_bytes(b"editor")
        with self.assertRaisesRegex(ValueError, "changed during refresh"):
            local_views.replace_if_unchanged(self.target, expected, b"remote")
        self.assertEqual(self.target.read_bytes(), b"editor")

    def test_unregistered_local_layout_is_reported_and_left_in_place(self):
        extra = self.root / ".Draft.views.json"
        extra.write_bytes(b"draft")
        for check in (False, True):
            with self.assertRaisesRegex(ValueError, "Unregistered local layout"):
                self.refresh(check)
        self.assertEqual(extra.read_bytes(), b"draft")
        self.assertFalse(self.target.exists())
