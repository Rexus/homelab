"""First-template -> bootstrap-host -> IaC path, without a circular bootstrap owner."""

import re
import shutil
import subprocess
import unittest
import xml.etree.ElementTree as ET

from test_tier_diagrams import figure_sources

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


class BootstrapGuide(TierRepositoryTestCase):
    def test_foundation_prepares_hosts_and_templates_before_bootstrap_and_iac(self):
        self.generate()
        for docs in (UPSTREAM / 'docs', self.root / 'verify-architecture/docs/auto-docs'):
            foundation = (docs / 'deployment/foundation/README.md').read_text()
            for page, order in (
                ('README.md', ['foundation-bootstrap-reference', 'foundation-bootstrap-guest-realization',
                               'proxmox-host-management-ssh', 'managed-linux-template']),
                ('bootstrap/README.md', ['foundation-bootstrap-guest-realization']),
            ):
                diagrams = figure_sources(docs / 'deployment/foundation' / page)
                self.assertEqual([ET.fromstring(svg).get('data-view-id') for svg in diagrams], order)
            steps = ('## Step 1: Prepare hosts and networks',
                     '## Step 2: Create the first Linux template manually',
                     '## Step 3: Prepare the bootstrap execution host',
                     '## Step 4: Configure the template catalog',
                     '## Step 5: Prepare the publication plan',
                     '## Step 6: Apply the accepted plan',
                     '## Step 7: Qualify disposable clones',
                     '## Step 8: Test guest backup and restore',
                     '## Step 9: Select the accepted Linux template',
                     '## Step 10: Qualify selected HA and balancing')
            self.assertEqual([foundation.index(step) for step in steps],
                             sorted(foundation.index(step) for step in steps))
            self.assertIn('No API token, Terraform or GitLab is needed', foundation)
            self.assertIn('bootstrap/README.md', foundation)
            self.assertIn('Adoption leaves the bootstrap VM outside Terraform', foundation)
            self.assertIn('step-2-protect-provisioning-access-and-state', foundation)
            # Existing execution hosts skip the manual VM but rejoin before acquisition
            # and before qualifying the source for new service guests.
            manual = foundation.split(steps[1])[1].split(steps[2])[0]
            self.assertIn('](#step-3-prepare-the-bootstrap-execution-host)', manual)
            bootstrap = (docs / 'deployment/foundation/bootstrap/README.md').read_text()
            storage = bootstrap.split('## Step 3:')[1].split('### 3a:')[0]
            self.assertIn('](#step-5-select-tool-acquisition)', storage)
            trial = foundation.split(steps[6])[1].split(steps[7])[0]
            self.assertIn('template-lifecycle.md#how-is-a-managed-linux-revision-qualified)', trial)
            selection = foundation.split(steps[8])[1].split(steps[9])[0]
            self.assertIn('default_linux_vm_template_id', selection)
            self.assertIn('template-baselines.json', selection)
            recovery = (docs / 'operations/06-resilience/recovery/bootstrap.md').read_text()
            branch = recovery.split('## 2.')[1].split('## 3.')[0]
            self.assertIn('](#7-select-the-authoritative-workspace-copy)', branch)
            self.assertIn('README.md#plan-for-every-failure)', recovery)
            path = (docs / 'paths/tier-0/README.md').read_text()
            self.assertIn('bootstrap execution host', path)
            handover = (docs / 'deployment/stage-09-development/procedures/handover.md').read_text()
            self.assertIn('foundation/bootstrap/README.md', handover)
            self.assertIn('`boot-1`', handover)
            self.assertIn('`iac-1`', handover)
        readme = (self.root / 'verify-tier-0/README.md').read_text()
        self.assertLess(readme.index('bootstrap execution host'), readme.index('bash scripts/proxmox-templates.sh init'))

    def test_manual_profile_is_not_an_invented_terraform_or_inventory_resource(self):
        guide = (UPSTREAM / 'docs/deployment/foundation/bootstrap/README.md').read_text()
        attachment = next(row for row in guide.splitlines() if row.startswith('| Guest attachment |'))
        for term in ('`admin` VNet', 'VLAN 14', 'Leave **VLAN Tag** blank'):
            self.assertIn(term, attachment)
        self.assertRegex(guide, r'host-management API and SSH endpoints\s+\(example VLAN 10\)')
        for term in ('**Manual:**', '`boot-1`', '`10.10.14.20/24`',
                     'Corosync or Ceph', 'not an IaC', 'outside', 'not a CI runner',
                     'one writer per root', 'independent recovery', 'not another name'):
            self.assertIn(term, guide)
        page = UPSTREAM / 'docs/deployment/foundation/bootstrap/README.md'
        diagram = ET.fromstring(figure_sources(page)[0])
        boxes = {node.get('data-model') or node.get('data-boundary'): node for node in diagram.iter()
                 if node.get('data-model') or node.get('data-boundary')}
        for child, parent in (('management', 'tier0'), ('HL-BOOT1-VM', 'management'),
                              ('HL-BOOT1-OS', 'HL-BOOT1-VM'), ('HL-BOOT1-TOOLS', 'HL-BOOT1-OS'),
                              ('HL-BOOT1-NIC', 'HL-BOOT1-VM'), ('HL-BOOT1-BOOT-DISK', 'HL-BOOT1-VM'),
                              ('HL-BOOT1-WORKSPACE-DISK', 'HL-BOOT1-VM')):
            self.assertEqual(boxes[child].get('data-parent'), parent)
        for key, label in (('VM', 'boot-1'), ('BOOT-DISK', 'scsi0'), ('WORKSPACE-DISK', 'scsi1'),
                           ('MGMT', 'GuestNetworkSegment'), ('NIC', 'ProxmoxVirtualNic'),
                           ('STORAGE', 'GuestStorageProvider'), ('PROVENANCE', 'provenance')):
            self.assertIn(label, ' '.join(boxes['HL-BOOT1-' + key].itertext()))
        bindings = {e.get('data-relation'): (e.get('data-from'), e.get('data-to'))
                    for e in diagram.iter() if e.get('data-kind') == 'dependency'}
        self.assertEqual(bindings['HL-BOOT1-SSH-BINDING'], ('HL-FOUNDATION-OPERATOR', 'HL-BOOT1-TOOLS'))
        self.assertEqual(bindings['HL-BOOT1-API-BINDING'], ('HL-BOOT1-TOOLS', 'HL-FOUNDATION-PROXMOX'))
        for tier in range(3):
            root = UPSTREAM / f'tier-{tier}'
            paths = list((root / 'terraform').rglob('*.tfvars.example'))
            paths += list((root / 'ansible/inventory').glob('*.example'))
            for path in paths:
                self.assertNotIn('boot-1', path.read_text(), str(path))

    def test_tools_artifacts_caller_trust_and_original_state_are_not_skipped(self):
        guide = (UPSTREAM / 'docs/deployment/foundation/bootstrap/README.md').read_text()
        for term in ('control-node-tooling.md#automation-vm-example', 'bash scripts/init-tier-repos.sh',
                     '/srv/tier0/artifacts', 'unpacked', 'original state',
                     'proxmox-tls.md#step-1-trust-the-bootstrap-ca',
                     'Browser trust on another workstation is insufficient', '--env-file .env.local',
                     'manual Linux template', 'not just tracked', 'never push ignored secrets', 'not boot'):
            self.assertIn(term, guide)
        trust = guide.index('proxmox-tls.md#step-1-trust-the-bootstrap-ca')
        token = guide.index('api-access.md#create-platform-automation-access')
        init = guide.index('bash scripts/proxmox-templates.sh init')
        self.assertLess(trust, token)
        self.assertLess(token, init)
        for package in ('git bash python3', 'python3-pyyaml', 'ca-certificates', 'openssl', 'xz unzip'):
            self.assertIn(package, guide)

    def test_manual_keys_and_attached_workspace_remain_explicit(self):
        guide = (UPSTREAM / 'docs/deployment/foundation/bootstrap/README.md').read_text()
        for term in ('one OpenSSH key per line', 'one or several approved public keys',
                     'workstation retains its own private key', 'before first boot',
                     'not automatic access from it to later guests', 'findmnt -T /srv/tier0',
                     'Clone > Full Clone', 'do not use a linked clone',
                     'backup with both', 'independent offline storage',
                     'mountpoint -q /srv/tier0', '/srv/tier0/src/homelab',
                     'PROXMOX_VE_TMPDIR=/srv/tier0/tmp/proxmox-upload',
                     'step-3e-bootstrap-offline.md', 'approved proxy/internal mirrors',
                     'step-3c-bootstrap-home.md', 'before installing tools or copying artifacts',
                     'independently and include it in bootstrap VM backup jobs'):
            self.assertIn(term, guide)
        self.assertNotIn('$HOME/src', guide)
        self.assertNotIn('mkfs', guide)
        offline = (UPSTREAM / 'docs/deployment/foundation/bootstrap/step-3e-bootstrap-offline.md').read_text()
        self.assertIn('scp ', offline)

    @unittest.skipUnless(shutil.which('bash'), 'Requires Bash')
    def test_manual_command_blocks_parse_without_executing_them(self):
        for relative in ('deployment/foundation/bootstrap/README.md',
                         'deployment/foundation/bootstrap/step-3c-bootstrap-home.md',
                         'deployment/foundation/bootstrap/step-3b-bootstrap-lvm.md',
                         'deployment/foundation/bootstrap/step-3e-bootstrap-offline.md', 'development/local-setup.md'):
            text = (UPSTREAM / 'docs' / relative).read_text()
            for block in re.findall(r'```bash\n(.*?)```', text, re.DOTALL):
                result = subprocess.run(['bash', '-n'], input=block, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == '__main__':
    unittest.main()
