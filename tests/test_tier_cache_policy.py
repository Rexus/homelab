"""Native Squid policy/cache/privacy acceptance, never a host service installation.

Architecture changes follow docs/engineering/implementation-binding.md. These
implementation checks do not establish site-level Tier 0 independence.

Set HOMELAB_SQUID or SQUID_TEST_BINARY to an installed or unpacked Squid binary.
An unpacked Debian/Ubuntu package must include its usr/lib and usr/share payloads.
Only localhost high ports and private temporary state are used; origin traffic
is sent to the fixture parent, never to the documentation-only destination IPs.
"""

from contextlib import contextmanager
from http.client import HTTPConnection, HTTPSConnection
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import errno
import json
import os
from pathlib import Path
import socket
import ssl
import shutil
import subprocess
import tempfile
import threading
import time
import unittest
from urllib.parse import urlsplit

from jinja2 import Environment, StrictUndefined
import yaml

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


SQUID = os.environ.get('HOMELAB_SQUID') or os.environ.get('SQUID_TEST_BINARY')
ANSIBLE = os.environ.get('ANSIBLE_PLAYBOOK') or shutil.which('ansible-playbook')
MAX_AGE = 4


def squid_environment(binary):
    package = Path(binary).resolve().parents[2]
    libraries = str(package / 'usr/lib/x86_64-linux-gnu')
    paths = (libraries, os.environ.get('LD_LIBRARY_PATH'))
    return dict(os.environ, LD_LIBRARY_PATH=os.pathsep.join(filter(None, paths)))


@contextmanager
def squid_fixture(role, *, origin_handler=None, control=None):
    """Run the rendered policy with a loopback parent. The default parent only serves HTTP."""
    import pwd

    calls = []
    lock = threading.Lock()

    class Origin(BaseHTTPRequestHandler):
        protocol_version = 'HTTP/1.1'

        def log_message(self, *args):
            pass

        def do_CONNECT(self):
            with lock:
                calls.append((self.path, dict(self.headers.items())))
            self.send_error(501, 'The fixture does not open tunnels')

        def do_GET(self):
            path = urlsplit(self.path).path
            with lock:
                calls.append((path, {key.lower(): value for key, value in self.headers.items()}))
                count = sum(entry[0] == path for entry in calls)
            policies = {
                '/private.rpm': 'private, max-age=600',
                '/no-store.rpm': 'no-store, max-age=600',
                '/no-cache.rpm': 'no-cache, max-age=600',
                '/authenticated.rpm': 'private, no-store',
                '/repodata/repomd.xml': 'public, max-age=0, must-revalidate',
            }
            metadata = path == '/repodata/repomd.xml'
            unchanged = metadata and self.headers.get('If-None-Match') == '"metadata-v1"'
            body = (path + ':' + str(1 if metadata else count)).encode()
            self.send_response(304 if unchanged else 200)
            self.send_header('Cache-Control', policies.get(path, 'public, max-age=' + str(MAX_AGE)))
            if path == '/variant.rpm':
                self.send_header('Vary', 'X-Architecture')
                body = self.headers['X-Architecture'].encode()
            # Also close the peer digest connection in the refusal fixture.
            if control is not None and control.get('close_connections'):
                self.send_header('Connection', 'close')
                self.close_connection = True
            if metadata:
                self.send_header('ETag', '"metadata-v1"')
            if not unchanged:
                self.send_header('Content-Type', 'application/octet-stream')
                self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            if not unchanged:
                self.wfile.write(body)

    with tempfile.TemporaryDirectory(prefix='homelab-squid-policy-') as temporary:
        work = Path(temporary)
        parent = ThreadingHTTPServer(('127.0.0.1', 0), origin_handler or Origin)
        thread = threading.Thread(target=parent.serve_forever, daemon=True)
        thread.start()
        try:
            binary = Path(SQUID).resolve()
            package = binary.parents[2]
            common = package / 'usr/share/squid'
            errors = common / 'errors'
            for language in ('templates', 'en'):
                if (errors / language / 'ERR_ACCESS_DENIED').is_file():
                    errors /= language
                    break
            if not errors.is_dir():
                # Some unpacked squid-common payloads have a dangling squid-langpack link.
                # Error-page bodies are not under test; status/admission still come from Squid.
                errors = work / 'errors'
                errors.mkdir()
                (errors / 'ERR_ACCESS_DENIED').write_text('<html><body>Fixture denial</body></html>')
            environment = squid_environment(binary)
            with socket.socket() as reservation:
                reservation.bind(('127.0.0.1', 0))
                port = reservation.getsockname()[1]
            hosts = work / 'hosts'
            hosts.write_text('192.0.2.99 repo.example.test\n192.0.2.98 unknown.example.test\n'
                             '192.0.2.97 example.test\n192.0.2.96 updates.example.test\n'
                             '192.0.2.95 mirror.updates.example.test\n'
                             '127.0.0.1 loop.example.test\n169.254.169.254 link.example.test\n')
            cache = work / 'cache'
            cache.mkdir()
            inputs = yaml.safe_load((role / 'defaults/main.yml').read_text())
            inputs.update(
                platform_fqdn='cache.fixture.test',
                cache_squid_http_port='127.0.0.1:' + str(port),
                cache_squid_cache_mem='8 MB', cache_squid_cache_mb=16,
                cache_squid_cache_dir=str(cache), cache_squid_l1_dirs=2, cache_squid_l2_dirs=2,
                cache_squid_allowed_cidrs=['127.0.0.2/32'],
                cache_squid_allowed_domains=['example.test', 'repo.example.test',
                                             '.updates.example.test', 'updates.example.test',
                                             'mirror.updates.example.test', 'loop.example.test', 'link.example.test'],
                cache_squid_upstream_proxy='127.0.0.1', cache_squid_upstream_port=parent.server_port,
                cache_squid_extra_options=[
                    'pid_filename ' + str(work / 'squid.pid'),
                    'cache_effective_user ' + pwd.getpwuid(os.getuid()).pw_name,
                    'logfile_daemon ' + str(package / 'usr/lib/squid/log_file_daemon'),
                    'unlinkd_program ' + str(package / 'usr/lib/squid/unlinkd'),
                    'mime_table ' + str(common / 'mime.conf'),
                    'icon_directory ' + str(common / 'icons'),
                    'error_directory ' + str(errors),
                    'hosts_file ' + str(hosts),
                    'dns_nameservers 127.0.0.1',
                    'pinger_enable off', 'netdb_filename none',
                    'buffered_logs off', 'shutdown_lifetime 0 seconds',
                ],
            )
            rendered = Environment(undefined=StrictUndefined).from_string(
                (role / 'templates/squid.conf.j2').read_text()).render(inputs)
            # Only fixed runtime log paths are relocated; ACLs/log format/freshness stay production-owned.
            config = work / 'squid.conf'
            config.write_text(rendered.replace('/var/log/squid/', str(work) + '/'))
            for flags in (['-k', 'parse'], ['-N', '-z']):
                result = subprocess.run([str(binary), '-f', str(config), *flags], env=environment,
                                        cwd=work, capture_output=True, text=True, timeout=15)
                if result.returncode:
                    raise AssertionError(result.stdout + result.stderr)
            with (work / 'process.log').open('w+') as output:
                process = subprocess.Popen([str(binary), '-N', '-d', '1', '-f', str(config)],
                                           env=environment, cwd=work, stdout=output, stderr=subprocess.STDOUT)
                try:
                    deadline = time.monotonic() + 10
                    while time.monotonic() < deadline and process.poll() is None:
                        try:
                            with socket.create_connection(('127.0.0.1', port), timeout=0.1):
                                break
                        except OSError:
                            time.sleep(0.05)
                    else:
                        output.seek(0)
                        raise AssertionError('Squid did not start:\n' + output.read())
                    if control is not None:
                        def set_domains(domains):
                            inputs['cache_squid_allowed_domains'] = domains
                            updated = Environment(undefined=StrictUndefined).from_string(
                                (role / 'templates/squid.conf.j2').read_text()).render(inputs)
                            config.write_text(updated.replace('/var/log/squid/', str(work) + '/'))
                            changed = subprocess.run([str(binary), '-f', str(config), '-k', 'reconfigure'],
                                env=environment, cwd=work, capture_output=True, text=True, timeout=15)
                            if changed.returncode:
                                raise AssertionError(changed.stdout + changed.stderr)
                        def stop_source():
                            parent.shutdown()
                            parent.server_close()
                            thread.join(timeout=5)
                        control['set_domains'] = set_domains
                        control['stop_source'] = stop_source
                        control['upstream_port'] = parent.server_port
                    yield port, calls, work / 'access.log'
                finally:
                    if process.poll() is None:
                        process.terminate()
                        try:
                            process.wait(timeout=10)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait(timeout=5)
        finally:
            parent.shutdown()
            parent.server_close()
            thread.join(timeout=5)


def request(port, target, method='GET', headers=None, source='127.0.0.1'):
    connection = HTTPConnection('127.0.0.1', port, timeout=5, source_address=(source, 0))
    try:
        connection.request(method, target, headers=headers or {})
        response = connection.getresponse()
        return response.status, response.read()
    finally:
        connection.close()


class PrivateCollection(TierRepositoryTestCase):
    def setUp(self):
        # Keep generated payload/cache I/O on native temporary storage, also for WSL checkouts.
        self.temp = tempfile.TemporaryDirectory(prefix='homelab-cache-policy-')
        self.addCleanup(self.temp.cleanup)
        self.parent = Path(self.temp.name) / 'workspace with spaces'
        self.root = self.parent / 'verify-iac'


@unittest.skipUnless(os.name != 'nt' and SQUID and Path(SQUID).is_file(),
                     'Set HOMELAB_SQUID or SQUID_TEST_BINARY to a native Squid binary')
class NativeCachePolicy(PrivateCollection):
    def test_unavailable_source_cannot_supply_a_new_or_expired_response(self):
        """HL-VC-INTAKE-FAILURE at the HTTP boundary without a package manager."""
        control = {'close_connections': True}
        role = UPSTREAM / 'tier-2/ansible/roles/cache_proxy'
        with squid_fixture(role, control=control) as (port, calls, _):
            target = 'http://repo.example.test/offline.rpm'
            warm = request(port, target)
            self.assertEqual(warm[0], 200)
            self.assertEqual(request(port, target), warm)
            # Squid may also request its own peer store digest.
            self.assertEqual([path for path, _ in calls if path.endswith('.rpm')], ['/offline.rpm'])
            control['stop_source']()
            before = len(calls)
            with socket.socket() as offline:
                offline.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                offline.bind(('127.0.0.1', control['upstream_port']))
                time.sleep(MAX_AGE + 1.1)
                with socket.socket() as probe:
                    self.assertEqual(probe.connect_ex(offline.getsockname()), errno.ECONNREFUSED)
                for url in (target, 'http://repo.example.test/cold.rpm'):
                    with self.subTest(target=url):
                        status, body = request(port, url)
                        self.assertTrue(500 <= status < 600, status)
                        self.assertNotIn(warm[1], body)
                        self.assertEqual(len(calls), before)

    @unittest.skipUnless(shutil.which('openssl'), 'Requires OpenSSL for disposable loopback TLS')
    def test_connect_keeps_peer_authentication_at_client(self):
        """HL-VC-INTAKE-CONNECT and HL-VC-INTAKE-SOURCE-TLS, local peer only."""
        cert = Path(self.temp.name) / 'peer.crt'
        key = cert.with_suffix('.key')
        subprocess.run(['openssl', 'req', '-new', '-newkey', 'rsa:2048', '-nodes', '-x509',
                        '-days', '1', '-subj', '/CN=repo.example.test',
                        '-addext', 'subjectAltName=DNS:repo.example.test',
                        '-keyout', str(key), '-out', str(cert)], check=True, capture_output=True, timeout=30)
        server = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        server.load_cert_chain(cert, key)
        seen = []

        class Peer(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_CONNECT(self):
                # The parent itself is the test peer. It never dials a requested destination.
                if self.path not in ('repo.example.test:443', 'example.test:443'):
                    self.send_error(403)
                    return
                self.connection.settimeout(5)
                self.send_response_only(200, 'Connection established')
                self.end_headers()
                try:
                    with server.wrap_socket(self.connection, server_side=True) as tls:
                        Payload(tls, self.client_address, self.server)
                except ssl.SSLError:
                    # The client assertions below require a specific certificate rejection.
                    return

        class Payload(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                seen.append((self.headers['Host'], self.path))
                body = f'origin response {len(seen)}'.encode()
                self.send_response(200)
                self.send_header('Cache-Control', 'public, max-age=600')
                self.send_header('Content-Length', str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        with squid_fixture(UPSTREAM / 'tier-2/ansible/roles/cache_proxy', origin_handler=Peer) as (port, _, _):
            def retrieve(host, context):
                client = HTTPSConnection('127.0.0.1', port, timeout=8, context=context)
                try:
                    client.set_tunnel(host, 443)
                    client.request('GET', '/update.rpm')
                    response = client.getresponse()
                    return response.status, response.read()
                finally:
                    client.close()

            trusted = ssl.create_default_context(cafile=str(cert))
            for expected in (b'origin response 1', b'origin response 2'):
                self.assertEqual(retrieve('repo.example.test', trusted), (200, expected))
            for host, context, reason in (
                ('repo.example.test', ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT), 'self-signed'),
                ('example.test', trusted, 'hostname mismatch'),
            ):
                with self.subTest(host=host):
                    with self.assertRaises(ssl.SSLCertVerificationError) as failure:
                        retrieve(host, context)
                    self.assertIn(reason, failure.exception.verify_message.lower())
            self.assertEqual(seen, [('repo.example.test', '/update.rpm')] * 2)

    def test_source_policy(self):
        self.exercise_policy(UPSTREAM / 'tier-2/ansible/roles/cache_proxy')

    def test_generated_policy(self):
        self.generate('--repo', 'tier-2')
        self.exercise_policy(self.root / 'verify-tier-2/ansible/roles/cache_proxy')

    def exercise_policy(self, role):
        with squid_fixture(role) as (port, calls, access_log):
            denied = [
                # Intentionally absent from hosts: admission must reject before DNS/destination lookup.
                ('GET', 'http://software-intake-denied.invalid/'),
                ('CONNECT', 'software-intake-denied.invalid:443'),
                ('GET', 'http://unknown.example.test/unknown.rpm'),
                ('CONNECT', 'unknown.example.test:443'),
                ('GET', 'http://repo.example.test:81/forbidden-port.rpm'),
                ('CONNECT', 'repo.example.test:80'),
                ('GET', 'http://192.0.2.99/ip-literal.rpm'),
                ('GET', 'http://loop.example.test/local.rpm'),
                ('GET', 'http://link.example.test/metadata'),
            ]
            for method, target in denied:
                with self.subTest(method=method, target=target):
                    self.assertEqual(request(port, target, method)[0], 403)
                    self.assertEqual(calls, [], 'Denied traffic reached the fixture parent')

            with self.subTest(client='outside-allowed-cidr'):
                self.assertEqual(request(port, 'http://repo.example.test/forbidden-client.rpm',
                                         source='127.0.0.3')[0], 403)
                self.assertEqual(calls, [], 'An unapproved client reached the fixture parent')

            for host in ('example.test', 'updates.example.test', 'mirror.updates.example.test'):
                with self.subTest(allowed_domain=host):
                    self.assertEqual(request(port, 'http://' + host + '/domain-check')[0], 200)

            target = 'http://repo.example.test/package.rpm'
            first = request(port, target, source='127.0.0.2')
            self.assertEqual(first[0], 200)
            self.assertEqual(request(port, target), first)
            self.assertEqual(sum(path == '/package.rpm' for path, _ in calls), 1,
                             'A fresh public response did not produce a cache hit')
            # Admission must still deny an unapproved client when the response is already cached.
            before = len(calls)
            for method, destination in [('GET', target), ('CONNECT', 'repo.example.test:443')]:
                with self.subTest(cached_client_denial=method):
                    self.assertEqual(request(port, destination, method, source='127.0.0.3')[0], 403)
                    self.assertEqual(len(calls), before, 'Rejected client reached the source')
            time.sleep(MAX_AGE + 0.2)
            expired = request(port, target)
            self.assertEqual(expired[0], 200)
            self.assertNotEqual(expired[1], first[1])
            self.assertEqual(sum(path == '/package.rpm' for path, _ in calls), 2,
                             'Origin max-age expiry was overridden')

            # HL-VC-INTAKE-HIT checks reuse across clients and separation of variants at one URL.
            variants = 'http://repo.example.test/variant.rpm'
            for architecture in ('x86_64', 'aarch64'):
                with self.subTest(architecture=architecture):
                    headers = {'X-Architecture': architecture}
                    before = len(calls)
                    for client in ('127.0.0.2', '127.0.0.1'):
                        self.assertEqual(request(port, variants, headers=headers, source=client),
                                         (200, architecture.encode()))
                        self.assertEqual(len(calls), before + 1,
                                         'Each variant needs one upstream request across both clients')
                    self.assertEqual(calls[-1][1]['x-architecture'], architecture)

            for path in ('/private.rpm', '/no-store.rpm', '/no-cache.rpm'):
                with self.subTest(cache_control=path):
                    for _ in range(2):
                        self.assertEqual(request(port, 'http://repo.example.test' + path)[0], 200)
                    self.assertEqual(sum(entry[0] == path for entry in calls), 2,
                                     'A privacy/revalidation directive was overridden')

            metadata = 'http://repo.example.test/repodata/repomd.xml'
            original = request(port, metadata)
            self.assertEqual(original[0], 200)
            self.assertEqual(request(port, metadata), original)
            validations = [headers for path, headers in calls if path == '/repodata/repomd.xml']
            self.assertEqual(len(validations), 2)
            self.assertEqual(validations[1].get('if-none-match'), '"metadata-v1"',
                             'Repository metadata was not conditionally revalidated')

            query_marker, auth_marker = 'fixture-query-marker', 'fixture-auth-marker'
            headers = {'Authorization': 'Bearer ' + auth_marker,
                       'Proxy-Authorization': 'Basic ' + auth_marker}
            for _ in range(2):
                result = request(port, 'http://repo.example.test/authenticated.rpm?token=' + query_marker,
                                 headers=headers)
                self.assertEqual(result[0], 200)
            self.assertEqual(sum(path == '/authenticated.rpm' for path, _ in calls), 2)

            expected = len(denied) + 1 + 3 + 3 + 4 + 6 + 2 + 2 + 2
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                lines = access_log.read_text().splitlines() if access_log.exists() else []
                if len(lines) >= expected:
                    break
                time.sleep(0.05)
            self.assertGreaterEqual(len(lines), expected, 'Access log was not flushed')
            records = [json.loads(line) for line in lines]
            raw = '\n'.join(lines)
            for marker in (query_marker, auth_marker, '/authenticated.rpm', '?token=', 'Bearer ', 'Basic '):
                self.assertNotIn(marker, raw)
            fields = {'event.type', 'timestamp', 'client.ip', 'destination.domain', 'http.request.method',
                      'http.response.status_code', 'proxy.result', 'error.code'}
            for record in records:
                self.assertEqual(set(record), fields)
                self.assertEqual(record['event.type'], 'software_intake.proxy')
                self.assertIsInstance(record['http.response.status_code'], int)
            self.assertTrue(any('HIT' in record['proxy.result'] for record in records))
            self.assertTrue(any(record['destination.domain'] == 'unknown.example.test'
                                and record['http.request.method'] == 'CONNECT'
                                and record['http.response.status_code'] == 403 for record in records))


@unittest.skipUnless(os.name != 'nt' and ANSIBLE, 'Requires native Ansible with ansible.utils/netaddr')
class NativeCachePreflight(PrivateCollection):
    def test_vip_and_peer_selection_in_source_and_generated_payload(self):
        """Render the actual cache handoff. No services, network probes or failover actions."""
        self.generate('--repo', 'tier-2', '--repo', 'shared')
        for label, tier, shared in (('source', UPSTREAM / 'tier-2', UPSTREAM / 'shared'),
                                    ('generated', self.root / 'verify-tier-2', self.root / 'verify-shared')):
            role = tier / 'ansible/roles/cache_proxy'
            helper = shared / 'ansible/roles/shared'
            inputs = (tier / 'ansible/group_vars/cache.yml.example').read_text()
            hosts = (tier / 'ansible/inventory/hosts.yml.example').read_text()
            selected = yaml.safe_load(hosts)['all']['children']['cache']['hosts']
            self.assertEqual(list(selected), ['cache-1', 'cache-2'])
            extended = yaml.safe_load(hosts.replace('# cache-3:', 'cache-3:'))
            members = list(extended['all']['children']['cache']['hosts'])
            self.assertEqual(members, [*selected, 'cache-3'])
            addresses = yaml.safe_load(inputs.replace('# cache-3:', 'cache-3:'))['platform_host_ips']
            defaults = yaml.safe_load((role / 'defaults/main.yml').read_text())
            checks = [task for task in yaml.safe_load((role / 'tasks/preflight.yml').read_text())
                      if 'ansible.builtin.assert' in task]
            config = yaml.safe_load((role / 'tasks/keepalived.yml').read_text())[0]
            plays = yaml.safe_load((tier / 'ansible/playbooks/deployment/outbound-cache.yml').read_text())
            validation = next(task for play in plays for task in play.get('tasks', [])
                              if task.get('ansible.builtin.include_role', {}).get('tasks_from') == 'keepalived_vip_validation')
            shared_tasks = yaml.safe_load((helper / 'tasks/keepalived_vip_validation.yml').read_text())
            owner = next(task for task in shared_tasks if 'exactly one host' in task['name'])
            takeover = next(task for task in shared_tasks if 'always' in task)
            for count, enabled in ((1, True), (2, True), (3, True), (3, False)):
                with self.subTest(owner=label, count=count, enabled=enabled):
                    work = Path(self.temp.name) / f'{label}-{count}-{enabled}'
                    work.mkdir()
                    group = {name: addresses[name] for name in members[:count]}
                    inventory = work / 'inventory.ini'
                    inventory.write_text('[cache]\n' + ''.join(f'{name} ansible_connection=local\n' for name in group))
                    values = defaults | yaml.safe_load(inputs) | dict(
                        ansible_os_family='RedHat', cache_keepalived_interface='eth0', platform_host_ips=group,
                        cache_validation_failover_enabled=enabled)
                    render = {'vars': config['vars'], 'when': config['when'], 'ansible.builtin.template': {
                        'src': str(helper / 'templates/keepalived.conf.j2'),
                        'dest': str(work / '{{ inventory_hostname }}.conf')}}
                    # Exercise the shared ownership assertion with one synthetic owner.
                    # Only evaluate the takeover guard, never its service-control block.
                    probe = {'vars': validation['vars'] | {'shared_keepalived_vip_owners': [members[0]]},
                             'when': validation['when'], 'block': [owner, {
                                 'ansible.builtin.debug': {'msg': 'TAKEOVER_ELIGIBLE'}, 'when': takeover['when']}]}
                    play = work / 'members.yml'
                    play.write_text(yaml.safe_dump([dict(hosts='cache', gather_facts=False, vars=values,
                                                         tasks=checks + [render, probe])], sort_keys=False))
                    result = subprocess.run([ANSIBLE, '-i', str(inventory), str(play)], cwd=work,
                                            capture_output=True, text=True, timeout=90)
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertIn('is owned by cache-1', result.stdout)
                    self.assertEqual('TAKEOVER_ELIGIBLE' in result.stdout, enabled and count > 1)
                    for index, (member, address) in enumerate(group.items()):
                        conf = (work / f'{member}.conf').read_text()
                        self.assertIn(f"    {values['cache_proxy_vip_cidr']}\n", conf)
                        self.assertIn(f'  priority {110 - index * 10}\n', conf)
                        if count == 1:
                            self.assertNotIn('unicast_', conf)
                        else:
                            self.assertIn(f'  unicast_src_ip {address}\n', conf)
                            peers = conf.split('unicast_peer {')[1].split('}')[0].split()
                            self.assertCountEqual(peers, [ip for ip in group.values() if ip != address])

    def test_unsafe_inputs_stop_before_render_in_source_and_generated_payload(self):
        self.generate('--repo', 'tier-2')
        work = Path(self.temp.name)
        inventory = work / 'hosts.ini'
        inventory.write_text('[cache]\nlocalhost ansible_connection=local\npeer ansible_connection=local\n')
        identity_error = 'Give every cache member a unique name and static IPv4 address'
        priority_error = 'Choose an integer VRID'
        cases = [
            ('vip-as-member', {'platform_host_ips': {'localhost': '192.0.2.1', 'peer': '192.0.2.50'}}, identity_error),
            ('same-ip', {'platform_host_ips': {'localhost': '192.0.2.1', 'peer': '192.0.2.1'}}, identity_error),
            ('dynamic-ip', {'platform_host_ips': {'localhost': '192.0.2.1', 'peer': 'dhcp'}}, identity_error),
            ('different-vip', {'cache_proxy_vip': '192.0.2.51'}, identity_error),
            ('invalid-vrid', {'cache_keepalived_virtual_router_id': 256}, priority_error),
            ('owner-priority', {'cache_keepalived_priority_base': 255}, priority_error),
            ('zero-last-priority', {'cache_keepalived_priority_base': 10}, priority_error),
            ('duplicate-priority', {'cache_keepalived_priority_step': 0}, priority_error),
            ('priority-increase', {'cache_keepalived_priority_step': -1}, priority_error),
            ('fractional-priority', {'cache_keepalived_priority_step': 1.5}, priority_error),
            ('vip-without-prefix', {'cache_keepalived_vip_cidr': '192.0.2.50'},
             'A missing or /0 prefix is not accepted'),
            ('vip-zero-prefix', {'cache_keepalived_vip_cidr': '192.0.2.50/0'},
             'A missing or /0 prefix is not accepted'),
            ('vip-placeholder-marker', {'cache_keepalived_vip_cidr': '192.0.2.50/<27'},
             'A missing or /0 prefix is not accepted'),
            ('vip-invalid-prefix', {'cache_keepalived_vip_cidr': '192.0.2.50/33'},
             'A missing or /0 prefix is not accepted'),
            ('dot-domain', {'cache_squid_allowed_domains': ['.']}, 'Use a source hostname or .domain suffix'),
            ('url-domain', {'cache_squid_allowed_domains': ['https://repo.example.test']},
             'Use a source hostname or .domain suffix'),
            ('unrestricted-cidr', {'cache_squid_allowed_cidrs': ['0.0.0.0/0']},
             'Select explicit permitted client CIDRs'),
            ('stale-override', {'cache_squid_refresh_patterns': ['. 0 20% 4320 max-stale=600']},
             'remove max-stale overrides'),
            ('private-override', {'cache_squid_refresh_patterns': ['. 0 20% 4320 ignore-private']},
             'Remove forced-cache refresh options'),
            ('extra-refresh-pattern', {'cache_squid_extra_options': [
                '# Legacy settings\n  refresh_pattern . 0 20% 4320 max-stale=600']},
             'Keep include, refresh_pattern, max_stale and offline_mode out'),
            ('extra-max-stale', {'cache_squid_extra_options': ['max_stale 1 hour']},
             'Keep include, refresh_pattern, max_stale and offline_mode out'),
            ('extra-offline', {'cache_squid_extra_options': ['offline_mode on']},
             'Keep include, refresh_pattern, max_stale and offline_mode out'),
            ('extra-include', {'cache_squid_extra_options': ['include /etc/squid/legacy.conf']},
             'Keep include, refresh_pattern, max_stale and offline_mode out'),
        ]
        for label, tier in (('source', UPSTREAM / 'tier-2'), ('generated', self.root / 'verify-tier-2')):
            role = tier / 'ansible/roles/cache_proxy'
            defaults = yaml.safe_load((role / 'defaults/main.yml').read_text())
            # Execute every native assertion, without the package-installation task.
            assertions = [task for task in yaml.safe_load((role / 'tasks/preflight.yml').read_text())
                          if 'ansible.builtin.assert' in task]
            for name, invalid, message in cases:
                with self.subTest(owner=label, invalid=name):
                    output = work / (label + '-' + name + '.conf')
                    inputs = dict(defaults, ansible_os_family='Debian',
                                  cache_keepalived_vip_cidr='192.0.2.50/24',
                                  platform_host_ips={'localhost': '192.0.2.1', 'peer': '192.0.2.2'},
                                  cache_squid_allowed_cidrs=['192.0.2.0/24'],
                                  cache_squid_allowed_domains=['repo.example.test'])
                    inputs.update(invalid)
                    tasks = assertions + [{'name': 'Render only after valid source policy',
                                           'ansible.builtin.template': {
                                               'src': str(role / 'templates/squid.conf.j2'),
                                               'dest': str(output), 'mode': '0600'}}]
                    play = work / 'preflight.yml'
                    play.write_text(yaml.safe_dump([{
                        'hosts': 'localhost', 'gather_facts': False, 'vars': inputs, 'tasks': tasks,
                    }]))
                    environment = dict(os.environ, ANSIBLE_LOCAL_TEMP=str(work / 'ansible-local'))
                    result = subprocess.run([ANSIBLE, '-i', str(inventory), str(play)], env=environment,
                                            capture_output=True, text=True, timeout=60)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(message, result.stdout, result.stdout + result.stderr)
                    self.assertNotIn('TASK [Render only after valid source policy]', result.stdout)
                    self.assertFalse(output.exists())


if __name__ == '__main__':
    unittest.main()
