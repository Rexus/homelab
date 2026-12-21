"""CA runtime ownership and generated references preserve controlled signing boundaries."""

import yaml

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


class CertificateAuthorityContracts(TierRepositoryTestCase):
    def test_design_and_generated_reference_preserve_separate_ca_functions(self):
        self.generate()
        for docs in (UPSTREAM / 'docs', self.root / 'verify-architecture/docs/auto-docs'):
            design = (docs / 'reference/capabilities/08-cryptography/01-certificate-authority.md').read_text()
            for expected in ('OpenXPKI Community', 'permanent infrastructure issuer',
                             'Enterprise-only', 'acme2certifier', 'DataVault', 'missing signing identity'):
                self.assertIn(expected, design)
            for issuer in ('Infrastructure', 'Identity'):
                # Dashed trust edges may carry labels in either native Mermaid layout.
                self.assertRegex(design, rf'Root -\.(?: [^.\n]+ \.)?-> {issuer}\b')
            self.assertRegex(design, r'(?:block:T0|subgraph T0)\b')
            self.assertIn('Authorized subordinate signing; no network route', design)
            self.assertIn('Vault remains a secret service', design)
            reference = (docs / 'reference/capabilities/03-reference-platform.md').read_text()
            self.assertIn('OpenXPKI Community', reference)
            self.assertIn('08-cryptography/README.md#completed-design', reference)
            self.assertIn('08-cryptography/01-certificate-authority.md#enrollment-and-publication', reference)
            self.assertIn('FreeIPA retains its own identity CA', design)
            overview = (docs / 'reference/capabilities/08-cryptography/README.md').read_text()
            self.assertIn('Optional application CA', overview)
            self.assertIn('Optional lab CA', overview)
            self.assertIn('do not automatically chain to', overview)

    def test_guides_name_actual_iac_and_controlled_integration_gates(self):
        self.generate()
        for docs in (UPSTREAM / 'docs', self.root / 'verify-architecture/docs/auto-docs'):
            prefix = '<prefix>' if docs == UPSTREAM / 'docs' else 'verify'
            issuer = (docs / 'deployment/stage-02-trust/procedures/issuer.md').read_text()
            for expected in (f'{prefix}-tier-0', 'deployment/openxpki.yml', 'Debian 12', '2028-06-30'):
                self.assertIn(expected, issuer)
            self.assertIn('(../README.md)', issuer)
            installation = (docs / 'deployment/stage-02-trust/README.md').read_text()
            figures = (
                'CryptographicTrustSolution.svg', 'CryptographicTrustProductArchitecture.sysml',
                '**Cryptographic Trust | Certificate authority solution**',
                '## Step 1:', 'stage2-trust.svg', '## Step 3:', '## Step 4:',
                'HomelabIssuerProductArchitecture.svg', '## Step 11:',
                'HomelabOfflineCertificateAuthority.svg', '## Step 14:', 'HomelabIssuerObligations.svg',
            )
            offsets = [installation.index(mark) for mark in figures]
            self.assertEqual(offsets, sorted(offsets))
            self.assertNotIn('![', installation[:installation.index('![Certificate authority solution')])
            reference = (docs / 'reference/capabilities/08-cryptography/01-certificate-authority.md').read_text()
            self.assertIn('CryptographicTrustHandoff.svg', reference)
            self.assertIn('**Cryptographic Trust | Issuer readiness and recovery**', reference)
            for expected in ('template_vm_id', '--plan-only', 'foundation --terraform-only',
                             'extra_disks', 'openxpki_required_state_paths'):
                self.assertIn(expected, installation)
            self.assertNotIn('bash scripts/deploy.sh openxpki', issuer)
            identity = (docs / 'deployment/stage-05-identity/procedures/freeipa.md').read_text()
            for expected in ('## External CA integration gate', 'two-phase install',
                             'ipareplica_setup_ca: true', 'ipaserver_external_ca'):
                self.assertIn(expected, identity)
            offline = (docs / 'deployment/stage-02-trust/procedures/offline-root.md').read_text()
            self.assertIn('Keep `root_ca` empty', offline)
            self.assertIn('clca does not support concurrent writers', offline)
            operations = (docs / 'operations/03-cryptography/certificate-authority.md').read_text()
            self.assertIn('--playbook maintenance/openxpki.yml', operations)
            self.assertIn('crl_issuance', operations)
            self.assertIn('revoked serial rejected', operations)
        self.assertTrue((UPSTREAM / 'tier-0/ansible/roles/openxpki/tasks/main.yml').exists())
        self.assertNotIn('openxpki', (UPSTREAM / 'tier-0/.deployment-setups').read_text().splitlines())
        variables = yaml.safe_load((UPSTREAM / 'tier-0/ansible/group_vars/foundation.yml.example').read_text())
        self.assertNotIn('ipaserver_external_ca', variables)
        self.assertTrue(variables['ipareplica_setup_ca'])
        self.assertEqual(variables['foundation_freeipa_ca_mode'], 'external')

    def test_refresh_keeps_existing_internal_identity_inputs_without_rechaining(self):
        self.generate()
        variables = self.root / 'verify-tier-0/ansible/group_vars/foundation.yml'
        variables.write_text('foundation_freeipa_ca_mode: internal\n')
        self.generate('--refresh')
        self.assertEqual(yaml.safe_load(variables.read_text())['foundation_freeipa_ca_mode'], 'internal')
        example = variables.with_suffix('.yml.example')
        self.assertEqual(yaml.safe_load(example.read_text())['foundation_freeipa_ca_mode'], 'external')
        recipe = (UPSTREAM / 'tier-0/ansible/playbooks/deployment/identity-freeipa.yml').read_text()
        self.assertIn("foundation_freeipa_ca_mode | default('internal')", recipe)

    def test_generated_owned_design_and_hidden_checklist_keep_their_boundaries(self):
        self.generate()
        owned = self.root / 'verify-tier-0/docs/architecture/README.md'
        self.assertIn('Draft: OpenXPKI', owned.read_text())
        owned.write_text('# Selected site-specific CA\n')
        self.generate('--refresh')
        self.assertEqual(owned.read_text(), '# Selected site-specific CA\n')
        checklist = (UPSTREAM / '.ai/ca-implementation.md').read_text()
        self.assertIn('live CA acceptance remains outstanding', checklist)
        for repository in self.root.iterdir():
            self.assertFalse((repository / '.ai/ca-implementation.md').exists())
