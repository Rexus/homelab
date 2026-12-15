"""Isolated Tier 1 publication and reader recovery with no Tier 2 or upstream.

Feed the native verification and publication tasks signed fixture files in a
private directory. Acquisition failure uses the real source path. Successful
acquisition, sealing, ClamAV and Nginx have separate native tests. The loopback
TLS server here only exposes the publication tree to a fixture reader.

Run as the publisher in a disposable Linux user namespace with the repository's
Ansible collections, for example from tests/ with
unshare --user --map-root-user env USER=root LOGNAME=root python3 -B -m unittest -v test_tier_intake_recovery
"""

import hashlib
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import unittest

import yaml

from intake_pipeline_fixture import RUNTIME, tree_bytes
from intake_repository_fixture import RepositoryHttpsFixture, SignedRepositoryFixture
from tier_repo_test_support import TierRepositoryTestCase


ANSIBLE = os.environ.get('ANSIBLE_PLAYBOOK') or shutil.which('ansible-playbook')


@unittest.skipUnless(os.name != 'nt' and ANSIBLE and all(
    shutil.which(tool) for tool in ('curl', 'openssl', 'gpg', 'gpgv', 'gpgconf', 'file')),
    'Requires native Ansible, curl, OpenSSL, GnuPG and file')
class VerifiedPublicationRecovery(TierRepositoryTestCase):
    def setUp(self):
        if os.geteuid() != 0:
            self.skipTest('Moving read-only releases requires the root publisher in a disposable user namespace')
        temp = tempfile.TemporaryDirectory(prefix='intake-reader-')
        self.addCleanup(temp.cleanup)
        self.parent = Path(temp.name)
        self.root = self.parent / 'verify-iac'
        self.signer = SignedRepositoryFixture(self.parent)
        self.addCleanup(self.signer.close)
        keys = self.parent / 'keys'
        keys.mkdir()
        shutil.copyfile(self.signer.keyring, keys / 'fixture.gpg')
        # Reserve a loopback port without listening. There is no live supplier.
        unavailable = socket.socket()
        self.addCleanup(unavailable.close)
        unavailable.bind(('127.0.0.1', 0))
        self.origin = f'https://127.0.0.1:{unavailable.getsockname()[1]}'

    def candidate(self, content):
        artifact = self.parent / 'fixture.txt'
        artifact.write_bytes(content)
        self.signer.sign(artifact, self.parent / 'fixture.txt.sig')
        source = dict(name='fixture', kind='artifact', filename=artifact.name,
                      url=self.origin + '/fixture.txt', signature_url=self.origin + '/fixture.txt.sig',
                      sha256=hashlib.sha256(content).hexdigest(), key_fingerprint=self.signer.fingerprint)
        return source, {name: (self.parent / name).read_bytes() for name in ('fixture.txt', 'fixture.txt.sig')}

    def worker(self, source, files=None, failure=None, reporting_error=False):
        incidents = self.data / 'quarantine'
        before = set(incidents.glob('*/intake-quarantine.json'))
        values = dict(ansible_python_interpreter='/usr/bin/python3',
                      ansible_remote_tmp=str(self.parent / 'remote-tmp'), intake_owner='root',
                      intake_read_group='root', intake_scan_group='root',
                      intake_config_dir=str(self.parent), intake_data_dir=str(self.data),
                      intake_scan_user='root', intake_fetch_user='root',
                      intake_source=source, intake_emit_events=False, intake_failed_sources=[],
                      intake_max_file_mb=2, intake_max_scan_mb=4, intake_max_definition_age_days=2,
                      intake_environment={'NO_PROXY': '*', 'no_proxy': '*'})
        if files is None:
            tasks = [{'ansible.builtin.include_tasks': 'tasks/source.yml'}]
        else:
            sealed = Path(tempfile.mkdtemp(dir=self.data / 'publishing'))
            content = sealed / 'content'
            content.mkdir()
            for name, payload in files.items():
                (content / name).write_bytes(payload)
            initialize = yaml.safe_load((self.runtime / 'tasks/source.yml').read_text())[0]
            tasks = [initialize, {'ansible.builtin.set_fact': {
                'intake_phase': 'verification', 'intake_sealed': {'path': str(sealed)},
                'intake_verification_path': str(content),
                'intake_manifest': {name: hashlib.sha256(data).hexdigest() for name, data in files.items()},
                'intake_scanner_version': {'stdout': 'fixture only - no scan performed'},
            }}, {'block': [{'ansible.builtin.include_tasks': 'tasks/verify-artifact.yml'},
                           {'ansible.builtin.include_tasks': 'tasks/publish.yml'}],
                 'rescue': [{'ansible.builtin.include_tasks': 'tasks/quarantine.yml'}]}]
        tasks.append({'ansible.builtin.assert': {'that': [
            "intake_failed_sources == ['fixture']" if failure else "intake_failed_sources == []",
            "intake_reporting_errors == ['fixture']" if reporting_error else
            "intake_reporting_errors | default([]) == []",
            "not intake_committed" if failure else "intake_committed"]}})
        play = self.runtime / 'reader-test.json'
        play.write_text(json.dumps([dict(hosts='localhost', connection='local', gather_facts=False,
                                         vars=values, tasks=tasks)]))
        env = dict(os.environ, ANSIBLE_NOCOLOR='1', HOME=str(self.parent))
        env.pop('ANSIBLE_CONFIG', None)
        result = subprocess.run([ANSIBLE, '-i', 'localhost,', str(play)], cwd=self.runtime,
                                capture_output=True, text=True, env=env, timeout=90)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        added = set(incidents.glob('*/intake-quarantine.json')) - before
        self.assertEqual(len(added), 1 if failure else 0)
        if failure:
            self.assertIn(failure, result.stdout)
            return json.loads(added.pop().read_text())
        if reporting_error:
            self.assertIn('Recognize the selected version even if the write reported an error', result.stdout)

    def read(self, service, path):
        self.assertTrue(path.startswith('/approved/fixture/'))
        return subprocess.check_output(['curl', '--disable', '--noproxy', '*', '--fail', '--silent',
                                        '--show-error', '--max-time', '5', '--cacert', str(service.certificate),
                                        service.url + path.removeprefix('/approved')])

    def check_copy(self, directory):
        pin = json.loads((directory / 'selection.json').read_text())
        file = directory / pin['filename']
        digest_ok = hashlib.sha256(file.read_bytes()).hexdigest() == pin['sha256']
        result = subprocess.run(['gpgv', '--homedir', str(directory), '--keyring', str(directory / 'publisher.gpg'),
                                 '--status-fd=1', str(file) + '.sig', str(file)], capture_output=True, text=True)
        signature_ok = result.returncode == 0 and 'VALIDSIG ' + pin['key_fingerprint'] + ' ' in result.stdout
        return digest_ok, signature_ok

    def runtimes(self):
        self.generate('--repo', 'tier-1')
        generated = self.root / 'verify-tier-1/ansible/roles/software_intake/files/runtime'
        for label, runtime in [('source', RUNTIME), ('generated', generated)]:
            self.runtime = self.parent / label
            shutil.copytree(runtime, self.runtime)
            self.data = self.runtime / 'data'
            for subdir in ('staging', 'publishing', 'quarantine', 'public'):
                (self.data / subdir).mkdir(parents=True)
            yield label

    def test_discovery_error_after_rename_preserves_the_actual_selection(self):
        source, files = self.candidate(b'signed release before reporting error\n')
        for label in self.runtimes():
            with self.subTest(runtime=label):
                # Inject only the module's failure return, after its real atomic copy.
                publish = self.runtime / 'tasks/publish.yml'
                tasks = yaml.safe_load(publish.read_text())
                selection = next(task for task in tasks if task['name'] == 'Atomically select the approved discovery record')
                selection['failed_when'] = True
                publish.write_text(yaml.safe_dump(tasks, sort_keys=False))
                self.worker(source, files, reporting_error=True)
                public = self.data / 'public/fixture'
                selected = json.loads((public / 'latest.json').read_text())
                version = public / selected['version']
                receipt = json.loads((version / 'receipt.json').read_text())
                self.assertEqual((receipt['version'], receipt['source'], receipt['verdict']),
                                 (selected['version'], source['name'], 'approved'))
                self.assertEqual(tree_bytes(version / 'content'), files)

    def test_retained_release_and_independent_copy_survive_refusal_and_return(self):
        for label in self.runtimes():
            with self.subTest(runtime=label):
                self.exercise_reader()

    def exercise_reader(self):
        public = self.data / 'public/fixture'
        first, files = self.candidate(b'first signed version\n')
        bad = files | {'fixture.txt': b'different bytes\n'}
        self.worker(first, bad, failure='Artifact changed between acquisition and assessment')
        self.assertFalse((public / 'latest.json').exists())
        self.worker(first, files)
        before = tree_bytes(public)
        version = json.loads(before['latest.json'])['version']
        incident = self.worker(first, failure='Acquire a bounded candidate over verified TLS')
        self.assertEqual(incident['reason'], 'acquisition_failed')
        second, new_files = self.candidate(b'second signed version\n')
        forged = new_files | {'fixture.txt.sig': files['fixture.txt.sig']}
        incident = self.worker(second, forged, failure='BADSIG')
        self.assertEqual(incident['reason'], 'publisher_or_integrity_failure')
        self.assertEqual(tree_bytes(public), before)

        service = RepositoryHttpsFixture(self.data / 'public', self.runtime)
        recovery = self.runtime / 'recovery'
        recovery.mkdir()
        (recovery / 'selection.json').write_text(json.dumps(first | {'version': version}))
        shutil.copyfile(self.signer.keyring, recovery / 'publisher.gpg')
        try:
            latest = json.loads(self.read(service, '/approved/fixture/latest.json'))
            base = f'/approved/fixture/{version}/'
            self.assertEqual(latest, dict(schema=1, source='fixture', version=version,
                                          content_path=base + 'content/', receipt_path=base + 'receipt.json'))
            receipt = json.loads(self.read(service, latest['receipt_path']))
            self.assertEqual((receipt['verdict'], receipt['source'], receipt['version']),
                             ('approved', 'fixture', version))
            for name in files:
                data = self.read(service, latest['content_path'] + name)
                self.assertEqual(hashlib.sha256(data).hexdigest(), receipt['files'][name])
                (recovery / name).write_bytes(data)
            self.assertEqual(self.check_copy(recovery), (True, True))

            self.worker(second, new_files)
            selected = self.read(service, '/approved/fixture/latest.json')
            self.assertNotEqual(json.loads(selected)['version'], version)
            self.assertEqual(self.read(service, latest['content_path'] + 'fixture.txt'), files['fixture.txt'])

            retained = public / version / 'receipt.json'
            retained.chmod(0o640)
            retained.write_text(json.dumps(receipt | {'verdict': 'quarantined'}))
            retained.chmod(0o440)
            prior = tree_bytes(public)
            incident = self.worker(first, files, failure='A retained version disagrees with its identity')
            self.assertEqual(incident['reason'], 'publication_failed')
            self.assertEqual(tree_bytes(public), prior)
            self.assertEqual(self.read(service, '/approved/fixture/latest.json'), selected)
        finally:
            service.close()

        # Tier 1 is also offline. The pin and key come from independent inputs.
        self.assertEqual(self.check_copy(recovery), (True, True))
        (recovery / 'fixture.txt.sig').write_bytes(new_files['fixture.txt.sig'])
        self.assertEqual(self.check_copy(recovery), (True, False))
        (recovery / 'fixture.txt').write_bytes(new_files['fixture.txt'])
        self.assertEqual(self.check_copy(recovery), (False, True))
