"""Generated manuals preserve read-only model provenance and third-party notices."""

import json

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


class FoundationDocumentation(TierRepositoryTestCase):
    def test_native_reference_snapshot_includes_notices_and_current_navigation(self):
        self.generate('--repo', 'architecture')
        repository = self.root / 'verify-architecture'
        manual = repository / 'docs/auto-docs'
        # Match the entire tree so old owner paths and adjacent workbench drafts cannot leak through.
        source_root = UPSTREAM / 'architecture/model'
        published = manual / 'architecture/model'
        native = {p.relative_to(source_root) for p in source_root.rglob('*')
                  if p.suffix in ('.sysml', '.kerml') and p.is_file()}
        self.assertEqual({p.relative_to(published) for p in published.rglob('*') if p.is_file()}, native)
        for relative in native:
            self.assertEqual((published / relative).read_bytes(), (source_root / relative).read_bytes())
        for relative in ('architecture/model/HomelabProject.sysml',
                         'architecture/model/views/HomelabPlacementViews.sysml',
                         'architecture/model/configurations/ThreeHostBaseline.sysml',
                         'architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml',
                         'architecture/generated/HomelabSystemOverall.svg',
                         'architecture/generated/HomelabSystemContext.svg',
                         'architecture/generated/HomelabThreeHostPlacement.svg',
                         'architecture/generated/HomelabConfigurationDesign.svg',
                         'architecture/generated/platform/SharedPlatformSolution.svg',
                         'architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg',
                         'third-party/sysmod/LICENSE', 'third-party/sysmod/source.json',
                         'third-party/sysmod/PercentageReferentialConstraint.patch'):
            self.assertEqual((manual / relative).read_bytes(), (UPSTREAM / relative).read_bytes())
        diagram = 'engineering/engineering-plan.svg'
        self.assertEqual((manual / diagram).read_bytes(), (UPSTREAM / 'docs' / diagram).read_bytes())
        self.assertIn('](engineering-plan.svg)', (manual / 'engineering/methodology.md').read_text())
        guidance = (manual / 'AGENTS.md').read_text()
        self.assertIn('UPSTREAM REFERENCE — DO NOT EDIT', guidance)
        self.assertIn('[README](../../README.md)', guidance)
        entry = (manual / 'architecture/README.md').read_text()
        self.assertIn('UPSTREAM REFERENCE — DO NOT EDIT', entry)
        self.assertIn('../AGENTS.md', entry)
        self.assertIn('generated/HomelabThreeHostPlacement.svg', entry)
        self.assertIn('generated/HomelabConfigurationDesign.svg', entry)
        for name in ('HomelabPlacement', 'HomelabConfiguration'):
            layout = f'scripts/skyview/{name}.views.json'
            self.assertEqual((manual / 'upstream' / layout).read_bytes(), (UPSTREAM / layout).read_bytes())
        # Follow the opening and acceptance diagrams to their model sources and versioned layouts.
        manifest = json.loads((manual / 'architecture/generated/manifest.json').read_bytes())
        views = {view['id']: view for view in manifest['views']}
        for view_id, source, layout in (
            ('foundation-bootstrap-reference', 'cloud-service-management/foundation/FoundationProductArchitecture',
             'HomelabFoundationReference'),
            ('foundation-bootstrap-guest-realization', 'cloud-service-management/bootstrap/BootstrapProductArchitecture',
             'BootstrapProductArchitecture'),
            ('shared-platform-solution', 'cloud-infrastructure/shared-platform/PlatformProductArchitecture',
             'PlatformProductArchitecture'),
            ('platform-use-case-coverage', 'cloud-infrastructure/shared-platform/PlatformUseCases',
             'PlatformUseCases'),
            ('platform-obligations', 'cloud-infrastructure/shared-platform/PlatformRequirements',
             'PlatformRequirements'),
            ('platform-guest-provisioning', 'cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture',
             'PlatformFunctionalArchitecture'),
            ('platform-guest-examples', 'platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture',
             'SoftwareIntakeProxyPair'),
        ):
            view = views[view_id]
            self.assertEqual(view['renderInput']['path'], f'architecture/model/{source}.sysml')
            selection = f'scripts/skyview/{layout}.views.json'
            self.assertEqual(view['selection'], selection)
            saved = (manual / 'upstream' / selection).read_bytes()
            self.assertEqual(saved, (UPSTREAM / selection).read_bytes())
            self.assertIn(view_id, {item['id'] for item in json.loads(saved)['views']})
        compatibility = (manual / 'third-party/sysmod/Compatibility.md').read_text()
        self.assertIn('UPSTREAM REFERENCE — DO NOT EDIT', compatibility)
        self.assertFalse((manual / 'architecture/model/HomelabSystemDesign.sysml').exists())
        self.assertFalse((manual / 'artifacts/architecture/catalog.json').exists())
        self.assertTrue((manual / 'reference/capabilities/README.md').is_file())
        self.assertFalse((manual / '01-architecture').exists())
