"""Exercise synthetic HTTP retrieval scenarios with real Squid/APT on loopback.

Retained implementation acceptance; this does not verify the new architecture model.
"""

from contextlib import ExitStack
from datetime import datetime, timezone
import errno
import hashlib
import json
import os
from pathlib import Path
import shutil
import socket
import tempfile
import time
import unittest

from apt_repository_fixture import AptRepository, command
from test_tier_cache_policy import SQUID, request, squid_environment, squid_fixture
from tier_repo_test_support import UPSTREAM

from intake_retrieval_expectations import compare, product_sources, retrieval_runs


def log_records(path):
    return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []


@unittest.skipUnless(os.name != 'nt' and SQUID and Path(SQUID).is_file()
                    and all(shutil.which(x) for x in ('apt-get', 'gpg', 'gpgconf', 'dpkg-deb')),
                    'Requires Linux/WSL, Squid, APT, GnuPG and dpkg-deb')
class NativeIntakeScenarios(unittest.TestCase):
    def test_signed_package_retrieval_scenarios(self):
        runs = retrieval_runs()
        tools = {}
        for name, binary, flag in (('squid', SQUID, '-v'), ('apt', 'apt-get', '--version'),
                                   ('gpg', 'gpg', '--version')):
            environment = squid_environment(binary) if name == 'squid' else None
            version = command([binary, flag], env=environment)
            self.assertEqual(version.returncode, 0, version.stderr)
            version_lines = version.stdout.splitlines()
            self.assertTrue(version_lines, name + ' version probe returned no output')
            tools[name] = version_lines[0]
        report = {'scope': 'Isolated Squid/APT implementation comparison; no deployed network or package installation',
            'executed_at': datetime.now(timezone.utc).isoformat(), 'sources': product_sources(UPSTREAM),
            'tools': tools, 'runs': {}}
        with ExitStack() as cleanup:
            temporary = cleanup.enter_context(tempfile.TemporaryDirectory(prefix='intake-product-'))
            repo = AptRepository(Path(temporary), UPSTREAM, runs)
            cleanup.callback(repo.close)
            control = {}
            with squid_fixture(UPSTREAM / 'tier-2/ansible/roles/cache_proxy',
                               origin_handler=repo.handler(), control=control) as (port, _, log):
                client = repo.client(port)
                update = repo.apt(client, 'update')
                self.assertEqual(update.returncode, 0, update.stdout + update.stderr)
                unknown = repo.apt(repo.client(port, name='unknown-key', trusted=False), 'update')
                self.assertNotEqual(unknown.returncode, 0, unknown.stdout + unknown.stderr)
                self.assertIn('NO_PUBKEY', unknown.stdout + unknown.stderr)
                report['metadata'] = {'trusted_exit': update.returncode, 'unknown_key_exit': unknown.returncode,
                    'unknown_key_rejected': 'NO_PUBKEY' in unknown.stdout + unknown.stderr}
                domains = ['repo.example.test']
                for key, run in runs.items():
                    inputs = run['inputs']
                    # This fixture refines the six checked single-object experiments. No port/client-policy variant is implied.
                    self.assertTrue(inputs['clientAllowed'] and inputs['portAllowed'])
                    name, path = repo.packages[key]
                    target = 'http://repo.example.test' + path
                    repo.available, repo.corrupt = True, not inputs['contentVerified']
                    control['set_domains'](domains)
                    self.wait_policy(port, allowed=True)
                    warm = None
                    if inputs['eligibleFreshResponse']:
                        warm = request(port, target)
                        self.assertEqual(warm[0], 200)
                        # Confirm a real cache hit before disabling the source.
                        at = len(repo.calls)
                        self.assertEqual(request(port, target), warm)
                        self.assertEqual(len(repo.calls), at)
                    if not inputs['destinationAllowed']:
                        control['set_domains'](['unknown.example.test'])
                        self.wait_policy(port, allowed=False)
                    repo.available = inputs['sourceAvailable']
                    # Synchronize logging before taking the measured request's baseline.
                    time.sleep(0.15)
                    before, log_start = len(repo.calls), len(log_records(log))
                    result = repo.apt(client, 'download', name, folder=key)
                    deadline = time.monotonic() + 5
                    while time.monotonic() < deadline and len(log_records(log)) == log_start:
                        time.sleep(0.05)
                    records = log_records(log)[log_start:]
                    self.assertTrue(records, result.stdout + result.stderr)
                    source_calls = repo.calls[before:]
                    self.assertTrue(all(c['path'] == path for c in source_calls), source_calls)
                    output = result.stdout + result.stderr
                    rejected = 'Hash Sum mismatch' in output
                    accepted = result.returncode == 0
                    status = records[-1]['http.response.status_code']
                    outcome = ('accepted' if accepted else 'verification-failed' if rejected else
                               'denied' if status == 403 else 'source-unavailable' if status >= 500 else 'unexpected-error')
                    files = list((client[0] / 'downloads' / key).glob('*.deb'))
                    digest = hashlib.sha256(files[0].read_bytes()).hexdigest() if accepted and len(files) == 1 else None
                    expected_digest = hashlib.sha256(repo.files[path]).hexdigest()
                    if accepted:
                        self.assertEqual(digest, expected_digest)
                    report['runs'][key] = {'scenario': run['scenario'], 'name': run['name'], 'inputs': inputs,
                        'expected': run['expected'], 'observed': {'accepted': accepted, 'outcome': outcome,
                            'sourceRequests': len(source_calls), 'verificationChecks': int(accepted or rejected)},
                        'http_status': status, 'proxy_results': [r['proxy.result'] for r in records],
                        'source_calls': source_calls, 'apt_exit': result.returncode, 'hash_mismatch': rejected,
                        'download_sha256': digest, 'expected_sha256': expected_digest,
                        'cache_prepared': warm is not None,
                        'stdout': result.stdout.replace(temporary, '<fixture>'),
                        'stderr': result.stderr.replace(temporary, '<fixture>')}
                    print(key + ': ' + outcome + ' / ' + ', '.join(report['runs'][key]['proxy_results']), flush=True)
        report['differences'] = compare(runs, report)
        target = os.environ.get('INTAKE_IMPLEMENTATION_REPORT')
        if target:
            path = Path(target)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(json.dumps(report, indent=2) + '\n')
        self.assertEqual(report['differences'], [], json.dumps(report['differences'], indent=2))

    def test_connection_refusal_stops_retrieval_without_stale_fallback(self):
        expected = dict(retrieval_runs()['RUN-source-failure']['expected'], sourceRequests=0)
        self.assertEqual(expected['outcome'], 'source-unavailable')
        observations = {'scope': 'Loopback Squid/APT; a bound non-listening upstream refuses TCP',
                        'scenario': 'RUN-source-failure', 'executed_at': datetime.now(timezone.utc).isoformat(),
                        'sources': product_sources(UPSTREAM), 'variants': {}}
        try:
            for variant in ('uncached', 'expired'):
                with self.subTest(cache=variant), ExitStack() as cleanup:
                    temporary = cleanup.enter_context(tempfile.TemporaryDirectory(prefix='intake-refusal-'))
                    repo = AptRepository(Path(temporary), UPSTREAM, {'RUN-source-failure': {}})
                    repo.package_max_age = 3
                    cleanup.callback(repo.close)
                    control = {}
                    source_handler = repo.handler()
                    source_handler.protocol_version = 'HTTP/1.0'  # No live keep-alive socket survives source shutdown.
                    port, _, log = cleanup.enter_context(squid_fixture(
                        UPSTREAM / 'tier-2/ansible/roles/cache_proxy', origin_handler=source_handler, control=control))
                    client = repo.client(port)
                    metadata = repo.apt(client, 'update')
                    self.assertEqual(metadata.returncode, 0, metadata.stdout + metadata.stderr)
                    name, path = repo.packages['RUN-source-failure']
                    target = 'http://repo.example.test' + path
                    if variant == 'expired':
                        first = request(port, target)
                        self.assertEqual(first[0], 200)
                        before = len(repo.calls)
                        self.assertEqual(request(port, target), first)
                        self.assertEqual(len(repo.calls), before, 'Cache preparation did not produce a hit')
                        time.sleep(repo.package_max_age + 1.1)
                    # Stop the actual source and reserve its original port without listening.
                    # Squid keeps its configured route; no HTTP-error stub or policy change is involved.
                    control['stop_source']()
                    refused = cleanup.enter_context(socket.socket())
                    refused.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                    refused.bind(('127.0.0.1', control['upstream_port']))
                    with socket.socket() as probe:
                        self.assertEqual(probe.connect_ex(refused.getsockname()), errno.ECONNREFUSED)
                    before, log_start = len(repo.calls), len(log_records(log))
                    result = repo.apt(client, 'download', name, folder=variant)
                    deadline = time.monotonic() + 5
                    while time.monotonic() < deadline and len(log_records(log)) == log_start:
                        time.sleep(0.05)
                    records = log_records(log)[log_start:]
                    output = result.stdout + result.stderr
                    files = list((client[0] / 'downloads' / variant).glob('*.deb'))
                    observed = {'accepted': result.returncode == 0,
                                'outcome': 'accepted' if result.returncode == 0 else 'source-unavailable',
                                'sourceRequests': len(repo.calls) - before,
                                'verificationChecks': int(result.returncode == 0 or 'Hash Sum mismatch' in output)}
                    observations['variants'][variant] = {'observed': observed, 'expected': expected,
                        'apt_exit': result.returncode,
                        'proxy_records': records, 'downloaded_packages': len(files),
                        'tcp_probe': 'ECONNREFUSED',
                        'stdout': result.stdout.replace(temporary, '<fixture>'),
                        'stderr': result.stderr.replace(temporary, '<fixture>')}
                    self.assertTrue(records, output)
                    self.assertTrue(all(500 <= r['http.response.status_code'] < 600 for r in records), records)
                    self.assertTrue(all(r['error.code'] in ('ERR_CONNECT_FAIL', 'ERR_CANNOT_FORWARD') for r in records), records)
                    if variant == 'expired':
                        self.assertTrue(any(r['proxy.result'].startswith('TCP_REFRESH_FAIL_ERR') for r in records),
                                        records)
                    self.assertFalse(files, 'A usable package escaped the failed retrieval')
                    for field, value in observed.items():
                        self.assertEqual(value, expected[field], (variant, field, output))
                    print('Connection refusal / ' + variant + ': retrieval stopped; no package verification or fallback', flush=True)
        finally:
            destination = os.environ.get('INTAKE_IMPLEMENTATION_REPORT')
            if destination:
                Path(destination).with_name('connection-refusal-observations.json').write_text(
                    json.dumps(observations, indent=2) + '\n', encoding='utf-8')

    def wait_policy(self, port, allowed):
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            try:
                status, _ = request(port, 'http://repo.example.test/admission-probe')
            except OSError:
                time.sleep(0.1)
                continue
            if (status != 403) == allowed:
                return
            time.sleep(0.1)
        self.fail('Squid did not apply the selected destination policy')


if __name__ == '__main__':
    unittest.main()
