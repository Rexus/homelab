"""Architecture readers can follow ordered, illustrated capability designs."""

import re

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


class ArchitectureOrder(TierRepositoryTestCase):
    def test_each_architecture_page_has_a_figure_in_source_and_generated_manual(self):
        self.generate()
        source = UPSTREAM / "docs/08-reference/capabilities"
        generated = self.root / "verify-architecture/docs/auto-docs/08-reference/capabilities"
        for page in source.rglob("*.md"):
            relative = page.relative_to(source)
            for root in (source, generated):
                content = (root / relative).read_text(encoding="utf-8")
                self.assertRegex(content, r"```mermaid\s|!\[[^]]*\]\([^)]+\.(?:svg|png)\)",
                                 str(root / relative))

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

    def test_figures_have_explanatory_captions_in_source_and_generated_manual(self):
        self.generate()
        source = UPSTREAM / "docs/08-reference/capabilities"
        generated = self.root / "verify-architecture/docs/auto-docs/08-reference/capabilities"
        for page in source.rglob("*.md"):
            for root in (source, generated):
                current = root / page.relative_to(source)
                text = current.read_text(encoding="utf-8")
                figures = list(re.finditer(
                    r"```mermaid\s*\n.*?\n```|\[?!\[[^]]*\]\([^)]+\.(?:svg|png)\)(?:\]\([^)]+\))?", text, re.S))
                self.assertTrue(figures, str(current))
                for figure in figures:
                    caption = text[figure.end():].lstrip().splitlines()[0]
                    self.assertRegex(caption, r"^\*Figure(?: \d+(?: -|:)|:) \S", f"{current}: {caption}")

    def test_reference_overview_links_current_model_before_capability_navigation(self):
        text = (UPSTREAM / "docs/08-reference/capabilities/README.md").read_text(encoding="utf-8")
        self.assertIn("supporting references", text)
        self.assertLess(text.index("../../../architecture/README.md"), text.index("## Capabilities"))
        self.assertLess(text.index("HomelabSystemOverall.svg"), text.index("## Capabilities"))
