"""Generated manuals preserve read-only model provenance and third-party notices."""

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


class FoundationDocumentation(TierRepositoryTestCase):
    def test_native_reference_snapshot_includes_notices_and_current_navigation(self):
        self.generate('--repo', 'architecture')
        repository = self.root / 'verify-architecture'
        manual = repository / 'docs/auto-docs'
        # A newly added contract/case must reach the generated manual unchanged too.
        for source in (UPSTREAM / 'architecture/models').rglob('*.sysml'):
            relative = source.relative_to(UPSTREAM)
            self.assertEqual((manual / relative).read_bytes(), source.read_bytes())
        for relative in ('architecture/models/HomelabProject.sysml',
                         'architecture/models/views/HomelabPlacementViews.sysml',
                         'architecture/models/configurations/ThreeHostBaseline.sysml',
                         'architecture/models/platform/PlatformConfiguration.sysml',
                         'architecture/generated/HomelabSystemOverall.svg',
                         'architecture/generated/HomelabSystemContext.svg',
                         'architecture/generated/HomelabThreeHostPlacement.svg',
                         'architecture/generated/HomelabConfigurationDesign.svg',
                         'architecture/generated/software-intake/solution/SoftwareIntakeControlledProxyPair.svg',
                         'third-party/sysmod/LICENSE', 'third-party/sysmod/source.json',
                         'third-party/sysmod/PercentageReferentialConstraint.patch'):
            self.assertEqual((manual / relative).read_bytes(), (UPSTREAM / relative).read_bytes())
        guidance = (manual / 'AGENTS.md').read_text()
        self.assertIn('UPSTREAM REFERENCE — DO NOT EDIT', guidance)
        self.assertIn('[README](../../README.md)', guidance)
        entry = (manual / 'architecture/README.md').read_text()
        self.assertIn('UPSTREAM REFERENCE — DO NOT EDIT', entry)
        self.assertIn('../AGENTS.md', entry)
        self.assertIn('generated/HomelabThreeHostPlacement.svg', entry)
        self.assertIn('generated/HomelabConfigurationDesign.svg', entry)
        placement_layout = 'scripts/skyview/HomelabPlacement.views.json'
        self.assertEqual((manual / 'upstream' / placement_layout).read_bytes(),
                         (UPSTREAM / placement_layout).read_bytes())
        configuration_layout = 'scripts/skyview/HomelabConfiguration.views.json'
        self.assertEqual((manual / 'upstream' / configuration_layout).read_bytes(),
                         (UPSTREAM / configuration_layout).read_bytes())
        compatibility = (manual / 'third-party/sysmod/Compatibility.md').read_text()
        self.assertIn('UPSTREAM REFERENCE — DO NOT EDIT', compatibility)
        self.assertFalse((manual / 'architecture/models/HomelabSystemDesign.sysml').exists())
        self.assertFalse((manual / 'artifacts/architecture/catalog.json').exists())
        self.assertTrue((manual / '08-reference/capabilities/README.md').is_file())
        self.assertFalse((manual / '01-architecture').exists())
