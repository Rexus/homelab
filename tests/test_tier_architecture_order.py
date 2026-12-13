"""Architecture readers can find the published views and follow the documented behaviors."""

import json
import re
import xml.etree.ElementTree as ET

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


IMAGE = re.compile(r"\[?!\[[^\]\n]*\]\(([^)#\n]+\.svg)\)(?:\]\([^)]+\))?")
VIEW_DIRECTORY = "architecture/generated"


class ArchitectureOrder(TierRepositoryTestCase):
    def test_source_and_generated_manual_render_published_views_with_captions(self):
        self.generate()
        generated_root = self.root / "verify-architecture/docs/auto-docs"
        source = UPSTREAM / "docs/08-reference/capabilities"
        manifest = json.loads((UPSTREAM / VIEW_DIRECTORY / "manifest.json").read_text(encoding="utf-8"))
        registered = {entry["output"]: entry["id"] for entry in manifest["views"]}
        rendered = set()
        for page in source.rglob("*.md"):
            relative = page.relative_to(source)
            copies = ((page, UPSTREAM), (generated_root / "08-reference/capabilities" / relative, generated_root))
            results = []
            for document, root in copies:
                text = document.read_text(encoding="utf-8")
                views = []
                for image in IMAGE.finditer(text):
                    path = (document.parent / image[1]).resolve()
                    self.assertTrue(path.is_file(), f"{document}: {image[1]}")
                    view_root = (root / VIEW_DIRECTORY).resolve()
                    if not path.is_relative_to(view_root):
                        continue
                    name = path.relative_to(view_root).as_posix()
                    self.assertIn(name, registered, str(document))
                    self.assertEqual(ET.parse(path).getroot().get("data-view-id"), registered[name], str(document))
                    remainder = text[image.end():].lstrip()
                    surrounding = "\n\n".join(remainder.split("\n\n", 2)[:2])
                    self.assertTrue(surrounding.split('In SkyView, open ', 1)[0].strip(), str(document))
                    self.assertIn("In SkyView, open ", surrounding, str(document))
                    views.append(registered[name])
                results.append(views)
            source_views, generated_views = results
            self.assertEqual(source_views, generated_views, str(relative))
            rendered.update(results[0])
        self.assertIn("system-overall", rendered)

    def test_folders_and_detail_files_expose_a_foundation_first_reading_order(self):
        root = UPSTREAM / "docs/08-reference/capabilities"
        folders = sorted(path.name for path in root.iterdir() if path.is_dir())
        entries = sorted(path.name for path in root.iterdir() if path.name != "README.md")
        self.assertEqual([int(name[:2]) for name in entries], list(range(1, 12)))
        self.assertLess(folders.index("07-software-intake"), folders.index("09-identity"))
        self.assertTrue((root / "04-hosting/02-provisioning.md").is_file())
        for directory in root.rglob("*"):
            if directory.is_dir():
                numbers = sorted(int(page.name[:2]) for page in directory.glob("*.md")
                                 if page.name != "README.md")
                self.assertEqual(numbers, list(range(1, len(numbers) + 1)), str(directory))
        for page in root.rglob("*.md"):
            if page.name != "README.md":
                self.assertRegex(page.name, r"^\d{2}-", str(page))

    def test_proxy_sequence_distinguishes_cached_http_and_https_tunnels(self):
        page = UPSTREAM / "docs/08-reference/capabilities/07-software-intake/README.md"
        text = page.read_text(encoding="utf-8")
        exchanges = re.findall(r"```mermaid\s*\n(?:%%\{init:.*?\}%%\n)?(sequenceDiagram.*?)\n```", text, re.S)
        self.assertEqual(len(exchanges), 2)
        tunnel, cache = exchanges
        self.assertIn("CONNECT source:443", tunnel)
        self.assertIn("No payload caching, interception or scanning", tunnel)
        for failure in ("Connection failed", "Source TLS rejected", "Publisher verification failed"):
            self.assertIn(f"else {failure}", tunnel)
        self.assertNotIn("Return cached response", tunnel)
        self.assertIn("Fresh eligible cache hit", cache)
        self.assertIn("Return cached response", cache)
        for exchange in exchanges:
            self.assertIn("Check client, destination and port", exchange)
            self.assertIn("Verify trusted metadata / signatures", exchange)

    def test_reference_overview_links_current_model_before_capability_navigation(self):
        text = (UPSTREAM / "docs/08-reference/capabilities/README.md").read_text(encoding="utf-8")
        self.assertIn("supporting references", text)
        self.assertLess(text.index("../../../architecture/README.md"), text.index("## Capabilities"))
        self.assertLess(text.index("HomelabSystemOverall.svg"), text.index("## Capabilities"))
