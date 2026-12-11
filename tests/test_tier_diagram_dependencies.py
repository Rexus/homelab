"""Check dependency, ownership and recovery claims in the guides and their views."""

import json
import re
import unittest
import xml.etree.ElementTree as ET

import yaml

from test_tier_diagrams import (BACKUP_SVG, INTAKE_SVG, K8S_PLATFORM_SVG, LAB_SVG, PKCS11_SVG, PLATFORM_SVG, RUNNER_SVG,
                                RUNTIME_SVG, SECRETS_SVG, SIGNAL_SVG, TELEMETRY_SVG, TRUST_SVG, USB_SVG)
from tier_repo_test_support import UPSTREAM


DOCS = UPSTREAM / "docs"
VIEWS = UPSTREAM / "architecture/generated"
LINK = re.compile(r"\]\(([^)#]+)(?:#[^)]*)?\)")
IMAGE = re.compile(r"!\[[^\]\n]+\]\(([^)#\n]+\.svg)\)")


def section(document, title):
    text = document.read_text(encoding="utf-8")
    heading = re.search(rf"(?m)^(#+) {re.escape(title)}\s*$", text)
    if not heading:
        raise AssertionError(f"{document}: missing section {title!r}")
    remaining = text[heading.end():]
    next_heading = re.search(rf"(?m)^#{{1,{len(heading[1])}}} ", remaining)
    return remaining[:next_heading.start()] if next_heading else remaining


def image_targets(document):
    text = document.read_text(encoding="utf-8")
    return [(document.parent / relative).resolve() for relative in IMAGE.findall(text)]


def has_reference(document, asset):
    return any("://" not in relative and (document.parent / relative).resolve() == asset.resolve()
               for relative in LINK.findall(document.read_text(encoding="utf-8")))


def relationship_rows(text):
    return {tuple(re.sub(r"\s*·\s*", " ", value.strip()) for value in row)
            for row in re.findall(r"(?m)^\| ([^|\n]+) \| ([^|\n]+ [→⇢↔]) \| ([^|\n]+) \|$", text)}


def named_members(text, owner):
    return next(re.split(r"<br\s*/?>", members) for scope, members in
                re.findall(r"(?m)^\| ([^|\n]+) \| ([^|\n]+) \|$", text)
                if scope.rstrip().endswith(owner))


class DiagramDependencies(unittest.TestCase):
    def test_usb_api_policy_and_direct_provider_access_have_distinct_paths(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        svg = ET.parse(USB_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}
        self.assertIs(parents[nodes['Clients']], svg)
        for child, parent in (('Interface', 'API'), ('Policy', 'API'), ('State', 'API'),
                              ('ProviderA', 'Pool'), ('ProviderB', 'Pool'), ('Custody', 'T0')):
            self.assertIs(parents[nodes[child]], nodes[parent])
        edges = {(edge.get('data-from'), edge.get('data-to'))
                 for edge in svg.findall('.//svg:path[@data-from]', namespace)}
        self.assertEqual(edges, {('Clients', 'Interface'), ('Clients', 'ProviderA'),
                                 ('Interface', 'Policy'), ('Policy', 'State'), ('Policy', 'ProviderA')})
        online = nodes['Online'].find('svg:rect', namespace)
        custody = nodes['Custody'].find('svg:rect', namespace)
        self.assertGreater(float(custody.get('y')), float(online.get('y')) + float(online.get('height')))

    def test_stage2_issuer_selection_keeps_root_custody_outside_connected_runtime(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        svg = ET.parse(TRUST_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}
        inputs = (UPSTREAM / 'tier-0/terraform/deployments/foundation/terraform.tfvars.example').read_text()
        guests = re.findall(r'^  "([^"]+)" = \{', inputs, re.M)
        self.assertEqual(guests, ['ca-1'])
        self.assertEqual(''.join(nodes['Issuer'].find('svg:text', namespace).itertext()), 'ca-1 / issuer VM')
        self.assertNotRegex(''.join(svg.itertext()), r'\bidm-\d+\b')
        for child, parent in (('Issuer', 'Crypto'), ('Engine', 'Issuer'), ('State', 'Issuer'),
                              ('Root', 'Offline'), ('Recovery', 'Offline'), ('Offline', 'T0')):
            self.assertIs(parents[nodes[child]], nodes[parent])
        online = nodes['Online'].find('svg:rect', namespace)
        offline = nodes['Offline'].find('svg:rect', namespace)
        self.assertGreater(float(offline.get('y')), float(online.get('y')) + float(online.get('height')))
        transfer = svg.find(".//svg:path[@data-from='Root'][@data-to='Issuer']", namespace)
        self.assertIn('transfer', transfer.get('class').split())
        self.assertEqual(svg.get('viewBox'), '0 0 960 720')
        self.assertEqual(nodes['Portal'].get('class'), 'traffic')
        self.assertEqual(nodes['Offline'].get('class'), 'custody')

    def test_access_and_publication_links_identify_the_actual_caller_and_listener(self):
        access = (DOCS / '08-reference/capabilities/05-networking/README.md').read_text(encoding="utf-8")
        self.assertTrue({
            ('External application client', 'Public HTTPS →', 'Public entry'),
            ('Public entry', 'Backend HTTPS →', 'Ingress / listener'),
            ('Ingress / listener', 'Service protocols →', 'Identity / trust / operations interfaces'),
            ('Approved administration entry', 'Authorized administration →',
             'Protected infrastructure administration'),
        }.issubset(relationship_rows(access)))

        supply = DOCS / '08-reference/capabilities/10-delivery/01-artifact-supply.md'
        published = VIEWS / 'software-delivery/ApprovedArtifactDelivery.svg'
        self.assertIn(published, image_targets(supply))
        artifact = ET.parse(published).getroot()
        self.assertEqual(artifact.get('data-view-id'), 'approved-artifact-delivery')
        artifact_edges = {node.get('data-relation'): (node.get('data-from'), node.get('data-to'))
                          for node in artifact.iter() if node.get('data-relation')}
        prefix = 'HL-ARTIFACT-DELIVERY-'
        expected = {
            'CANDIDATE': ('BUILD', 'REGISTRY'),
            'PULL': ('CONSUMER', 'REGISTRY'),
            'SELECTION': ('CONSUMER', 'RECONCILER'),
            'AUTHORITY': ('RECONCILER', 'RELEASE'),
        }
        self.assertEqual(artifact_edges, {prefix + relation: (prefix + caller, prefix + provider)
                                          for relation, (caller, provider) in expected.items()})

    def test_recovery_copies_and_keys_survive_the_protected_runtime(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        svg = ET.parse(BACKUP_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}
        for name in ('Backup', 'Offsite'):
            self.assertIs(parents[nodes[name]], nodes['Copies'])
        for name in ('Source', 'Target', 'Operator', 'Custody'):
            self.assertIs(parents[nodes[name]], svg)
        def rect(name):
            shape = nodes[name].find('svg:rect', namespace)
            return {key: float(shape.get(key)) for key in ('x', 'y', 'width', 'height')}
        operator, target, copies, custody = map(rect, ('Operator', 'Target', 'Copies', 'Custody'))
        self.assertLess(operator['x'] + operator['width'], target['x'])
        self.assertGreater(custody['y'], max(target['y'] + target['height'], copies['y'] + copies['height']))
        edges = {(edge.get('data-from'), edge.get('data-to')) for edge in svg.findall('.//svg:path[@data-from]', namespace)}
        self.assertEqual(edges, {('Source', 'Backup'), ('Backup', 'Offsite'), ('Backup', 'Target'),
                                 ('Offsite', 'Target'), ('Operator', 'Target'), ('Custody', 'Target')})
        guide = DOCS / '08-reference/capabilities/11-operations/04-backup-recovery.md'
        published = VIEWS / 'resilience/AuthorizedRecoveryPath.svg'
        self.assertIn(published, image_targets(guide))
        self.assertTrue(has_reference(guide, BACKUP_SVG))

    def test_external_entry_references_keep_the_real_interfaces(self):
        cases = (
            (LAB_SVG, '04-hosting/04-lab-environments.md', 'T2',
             (('Tenant', 'API'), ('Operator', 'Execution'), ('Execution', 'Nodes'))),
            (INTAKE_SVG, '07-software-intake/01-verification.md', 'T2',
             (('Proxy', 'Sources'), ('Worker', 'Proxy'), ('Consumer', 'Supply'))),
            (SECRETS_SVG, '08-cryptography/08-secrets.md', 'T0',
             (('Consumers', 'Service'), ('Service', 'State'), ('Service', 'Logs'), ('Recovery', 'Runtime'))),
        )
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        for asset, document, highest_owner, edges in cases:
            with self.subTest(document=document):
                svg = ET.parse(asset).getroot()
                nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
                owner = nodes[highest_owner].find('svg:rect', namespace)
                top, left = float(owner.get('y')), float(owner.get('x'))
                for actor in svg.findall("svg:g[@class='actor']", namespace):
                    rect = actor.find('svg:rect', namespace)
                    self.assertGreaterEqual(float(rect.get('y')), top, actor.get('id'))
                    self.assertLess(float(rect.get('x')) + float(rect.get('width')), left, actor.get('id'))
                for name in ('T1', 'T0'):
                    if name in nodes and name != highest_owner:
                        rect = nodes[name].find('svg:rect', namespace)
                        self.assertGreater(float(rect.get('y')), top, name)
                for source, destination in edges:
                    edge = svg.find(f".//svg:path[@data-from='{source}'][@data-to='{destination}']", namespace)
                    self.assertIsNotNone(edge, (source, destination))
                guide = DOCS / '08-reference/capabilities' / document
                self.assertTrue(has_reference(guide, asset))

    def test_secret_recovery_stays_below_connected_runtime(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        for asset, lower, upper in ((SECRETS_SVG, 'Recovery', 'Connected'),):
            with self.subTest(asset=asset.name):
                svg = ET.parse(asset).getroot()
                nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
                lower_rect = nodes[lower].find('svg:rect', namespace)
                upper_rect = nodes[upper].find('svg:rect', namespace)
                self.assertGreater(float(lower_rect.get('y')),
                                   float(upper_rect.get('y')) + float(upper_rect.get('height')))
        svg = ET.parse(SECRETS_SVG).getroot()
        runtime = svg.find(".//svg:g[@id='Runtime']", namespace)
        self.assertIsNone(runtime.find("svg:g[@id='Recovery']", namespace))
        self.assertIsNotNone(runtime.find("svg:g[@id='State']", namespace))

    def test_host_capacity_examples_track_the_shared_memory_profiles(self):
        profiles = json.loads((UPSTREAM / "shared/config/guest-sizes.json").read_text())["vm"]
        guide = DOCS / "08-reference/capabilities/04-hosting/01-runtime.md"
        example = section(guide, "How VM sizes fill a host")
        for profile in ("small", "medium", "large"):
            cores, memory = re.search(rf"\| {chr(96)}{profile}{chr(96)} \| (\d+) \| (\d+) GiB \|",
                                      example).groups()
            self.assertEqual(int(cores), profiles[profile]["cores"], profile)
            self.assertEqual(int(memory) * 1024, profiles[profile]["memory"], profile)
        budget = int(re.search(r"(\d+) GiB guest-memory budget", example)[1]) * 1024
        hosts = re.findall(r"(?m)^\| ([ABC]) \| (.+?) \| (\d+) of (\d+) units \|$", example)
        self.assertEqual([host for host, _, _, _ in hosts], ["A", "B", "C"])
        expected = {"A": {"large": 1}, "B": {"medium": 2}, "C": {"medium": 1, "small": 2}}
        for host, description, reserve, total in hosts:
            with self.subTest(host=host):
                counts = {size: int(count) for count, size in re.findall(r"(\d+) (small|medium|large)\b", description)}
                self.assertEqual(counts, expected[host])
                units = int(total)
                self.assertEqual((budget * int(reserve)) % units, 0)
                reserved = budget * int(reserve) // units
                allocated = sum(profiles[size]["memory"] * count for size, count in counts.items())
                self.assertEqual(allocated + reserved, budget)
                self.assertEqual(reserved, budget // 2)

    def test_runtime_keeps_shared_foundational_peers_and_delivery_owners_distinct(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        runtime = ET.parse(RUNTIME_SVG).getroot()
        nodes = {node.get('id'): node for node in runtime.iter() if node.get('id')}
        cluster = nodes['ControlNodes'].find('svg:rect', namespace)
        dedicated = nodes['Dedicated'].find('svg:rect', namespace)
        self.assertLess(float(cluster.get('x')) + float(cluster.get('width')), float(dedicated.get('x')))

        delivery = DOCS / "08-reference/capabilities/10-delivery/README.md"
        self.assertIn(VIEWS / 'software-delivery/TierOneDeliveryAuthority.svg', image_targets(delivery))
        overview = section(delivery, "Completed design")
        self.assertIn("source control retains reviewed definitions", overview.lower())
        self.assertIn("Tier 0 separately accepts sources", overview)

    def test_controller_inputs_and_scoped_changes_keep_their_real_direction(self):
        page = (DOCS / "08-reference/capabilities/10-delivery/02-controllers.md").read_text(encoding="utf-8")
        self.assertTrue({
            ('Reconciliation', 'Read state →', 'Accepted state Platform / apps'),
            ('Reconciliation', 'Apply state →', 'Managed services'),
            ('Release orchestration', 'Promote app →', 'Accepted state Platform / apps'),
            ('Control reconciliation', 'Read state →', 'Independent accepted state'),
            ('Control reconciliation', 'Apply state →', 'Control services'),
            ('Tier 1', 'Optional approved integration ⇢', 'Tier 2'),
        }.issubset(relationship_rows(page)))

    def test_cluster_foundation_and_runner_providers_keep_declared_order(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        svg = ET.parse(K8S_PLATFORM_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}
        for name in ('Apps', 'Reconcile', 'NodeServices'):
            self.assertIs(parents[nodes[name]], nodes['Cluster'])
        self.assertIs(parents[nodes['Existing']], nodes['T0'])
        positions = [float(nodes[name].find('svg:rect', namespace).get('x'))
                     for name in ('Apps', 'Reconcile', 'NodeServices')]
        self.assertEqual(positions, sorted(set(positions)))
        guide = DOCS / '03-deployment/stage-04-kubernetes/README.md'
        self.assertTrue(has_reference(guide, K8S_PLATFORM_SVG))

        runner = DOCS / "03-deployment/stage-09-development/step-14b-podman-runner.md"
        self.assertIn(VIEWS / 'software-delivery/BuildExecutionBoundaries.svg', image_targets(runner))
        outcome = section(runner, "Expected outcome: general Podman runner")
        self.assertTrue({
            ('GitLab Runner Scoped job identity', 'Starts jobs →', 'Podman Bounded build containers'),
            ('GitLab Runner Scoped job identity', 'HTTPS job polling →', 'GitLab Scoped job source'),
            ('Podman Bounded build containers', 'HTTPS artifact publication →',
             'OCI registry Approved artifact destination'),
        }.issubset(relationship_rows(outcome)))
        self.assertIn("Tier 1 › Delivery Edge Network / delivery_edge › runner-1 / VM", outcome)
        self.assertIn("Tier 1 › Application Network / application", outcome)

    def test_control_plane_and_edge_members_match_the_selected_inventory_groups(self):
        cases = [
            ("stage-04-kubernetes/README.md", "Tier 0 Kubernetes", "tier-0", "talos_control_plane", "k8ctl-"),
            ("stage-10-lab-environments/README.md", "Tier 2 Kubernetes / kubernetes",
             "tier-2", "talos_control_plane", "wctl-"),
            ("stage-07-delivery/procedures/edge-proxy.md", "Edge Services", "tier-2", "edge_load_balancers", "lb-"),
        ]
        for relative, scope, tier, group, prefix in cases:
            with self.subTest(page=relative):
                guide = DOCS / "03-deployment" / relative
                page = guide.read_text(encoding="utf-8")
                inventory = yaml.safe_load(
                    (UPSTREAM / tier / "ansible/inventory/hosts.yml.example").read_text(encoding="utf-8"))
                expected = sorted(inventory["all"]["children"][group]["hosts"])
                members = named_members(page, scope)
                visible = sorted(host for label in members for host in re.findall(rf"(?<![\w-]){prefix}\d+\b", label))
                self.assertEqual(visible, expected)

        public = (DOCS / '03-deployment/stage-10-lab-environments/step-4b-public-https.md').read_text(encoding="utf-8")
        edge_inventory = yaml.safe_load(
            (UPSTREAM / 'tier-2/ansible/inventory/hosts.yml.example').read_text(encoding="utf-8"))
        expected = sorted(edge_inventory['all']['children']['edge_load_balancers']['hosts'])
        members = named_members(public, "Edge Network / external_edge")
        visible = sorted(host for label in members for host in re.findall(r"(?<![\w-])lb-\d+\b", label))
        self.assertEqual(visible, expected)

    def test_controller_option_and_nodes_are_inside_the_runtime_they_extend(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        svg = ET.parse(PLATFORM_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}
        self.assertIs(parents[nodes['Cluster']], nodes['Network'])
        self.assertIs(parents[nodes['Nodes']], nodes['Cluster'])
        self.assertIs(parents[nodes['Added']], nodes['Cluster'])
        self.assertEqual(nodes['Cluster'].get('class'), 'kubernetes')
        names = []
        positions = []
        for number in (1, 2, 3):
            node = nodes[f'CP{number}']
            self.assertIs(parents[node], nodes['Nodes'])
            names.append(''.join(node.itertext()).strip())
            positions.append(float(node.find('svg:rect', namespace).get('y')))
        inputs = (UPSTREAM / 'tier-1/terraform/deployments/kubernetes/terraform.tfvars.example').read_text()
        self.assertEqual(names, re.findall(r'^  (pctl-\d+) = \{', inputs, re.M))
        self.assertEqual(positions, sorted(set(positions)))
        controller = ''.join(nodes['Controller'].itertext())
        self.assertIn('Tier 1 Flux / platform owner', controller)
        self.assertIn('Spinnaker / app promotion', controller)
        delivery = DOCS / '03-deployment/stage-07-delivery/README.md'
        self.assertIn(VIEWS / 'software-delivery/TierOneDeliveryAuthority.svg', image_targets(delivery))
        self.assertTrue(has_reference(delivery, PLATFORM_SVG))

    def test_signal_and_hardware_views_keep_actual_endpoints_and_counts(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        svg = ET.parse(SIGNAL_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        defaults = yaml.safe_load((UPSTREAM / 'tier-1/ansible/roles/observability_platform/defaults/main.yml').read_text())
        for node, key in (('Gateway', 'gateway'), ('Prepper', 'prepper'), ('Search', 'search')):
            self.assertEqual(int(nodes[node].get('data-replicas')), defaults[f'observability_{key}_replicas'])
        edges = {(edge.get('data-from'), edge.get('data-to')) for edge in svg.findall('.//svg:path[@data-from]', namespace)}
        self.assertEqual(edges, {('Apps', 'Gateway'), ('Gateway', 'Metrics'), ('Gateway', 'Prepper'), ('Prepper', 'Search')})
        svg = ET.parse(PKCS11_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}
        self.assertIs(parents[nodes['Client']], svg)
        client = nodes['Client'].find('svg:rect', namespace)
        owner = nodes['T0'].find('svg:rect', namespace)
        self.assertLess(float(client.get('x')) + float(client.get('width')), float(owner.get('x')))
        for number in (1, 2):
            self.assertIs(parents[nodes[f'H{number}']], nodes['Pool'])
            self.assertIs(parents[nodes[f'Token{number}']], nodes[f'Host{number}'])
            self.assertIs(parents[nodes[f'Host{number}']], nodes['T0'])
            network = nodes['Network'].find('svg:rect', namespace)
            host = nodes[f'Host{number}'].find('svg:rect', namespace)
            self.assertGreater(float(host.get('x')), float(network.get('x')) + float(network.get('width')))
            inputs = (UPSTREAM / 'tier-0/terraform/deployments/hsm/terraform.tfvars.example').read_text()
            member = re.search(rf'"hsm-{number}" = \{{(.*?)^  \}}', inputs, re.M | re.S)[1]
            self.assertIn(f'proxmox_node_name = "pve0{number}"', member)
            self.assertIn(f'mapping = "hsm-{number}-token"', member)
            self.assertRegex(member, r'network_zone_key\s*=\s*"cryptography"')
        edges = {(edge.get('data-from'), edge.get('data-to')) for edge in svg.findall('.//svg:path[@data-from]', namespace)}
        self.assertEqual(edges, {('Client', 'H1'), ('Client', 'H2'), ('H1', 'Token1'), ('H2', 'Token2')})
        recovery = nodes['Recovery'].find('svg:rect', namespace)
        network = nodes['Network'].find('svg:rect', namespace)
        self.assertGreater(float(recovery.get('y')), float(network.get('y')) + float(network.get('height')))

    def test_execution_owns_original_state_and_recovery_stays_outside_hosting(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        svg = ET.parse(RUNNER_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}
        def rect(name):
            shape = nodes[name].find('svg:rect', namespace)
            return {key: float(shape.get(key)) for key in ('x', 'y', 'width', 'height')}
        tier1, tier0, execution, services, online, recovery = map(rect, ('T1', 'T0', 'Execution', 'Services', 'Online', 'Recovery'))
        self.assertLess(tier1['y'] + tier1['height'], tier0['y'])
        self.assertLess(execution['x'] + execution['width'], services['x'])
        self.assertGreater(recovery['y'], online['y'] + online['height'])
        self.assertIs(parents[nodes['State']], nodes['Execution'])
        self.assertIs(parents[nodes['Recovery']], nodes['T0'])
        edges = {(edge.get('data-from'), edge.get('data-to')) for edge in svg.findall('.//svg:path[@data-from]', namespace)}
        self.assertEqual(edges, {('Runner', 'State'), ('Runner', 'Vault')})
        guide = DOCS / "03-deployment/stage-09-development/README.md"
        sequence = section(guide, "Step 18: Install the dedicated infrastructure runner")
        messages = [
            "iac-1 / trusted runner → Trusted GitLab project** — HTTPS job polling",
            "iac-1 / trusted runner → Original inputs and state** — Read original inputs and resource bindings",
            "iac-1 / trusted runner → Original inputs and state** — Retain updated bindings",
            "iac-1 / trusted runner → Trusted GitLab project** — HTTPS job results",
        ]
        positions = [sequence.index(message) for message in messages]
        self.assertEqual(positions, sorted(positions))
        self.assertTrue(has_reference(guide, RUNNER_SVG))
        self.assertIn('iac-1 / gitlab-runner', ''.join(nodes['Runner'].itertext()))

    def test_workload_service_selects_members_with_independent_queue_volumes(self):
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        svg = ET.parse(TELEMETRY_SVG).getroot()
        nodes = {node.get('id'): node for node in svg.iter() if node.get('id')}
        tier2 = nodes['T2'].find('svg:rect', namespace)
        tier1 = nodes['T1'].find('svg:rect', namespace)
        self.assertLess(float(tier2.get('y')) + float(tier2.get('height')), float(tier1.get('y')))
        edges = {(edge.get('data-from'), edge.get('data-to')) for edge in svg.findall('.//svg:path[@data-from]', namespace)}
        self.assertEqual(edges, {('App', 'Receiver'), ('Receiver', 'A'), ('Receiver', 'B'),
                                 ('A', 'QueueA'), ('B', 'QueueB'), ('Collect', 'Gateway')})
        values = (UPSTREAM / 'tier-2/ansible/roles/workload_telemetry/templates/values.yml.j2').read_text()
        self.assertIn('fullnameOverride: otel-agent', values)
        self.assertIn('replicaCount: 2', values)
        self.assertIn('volumeClaimTemplates:', values)
        self.assertIn('metrics-client', values)
        self.assertIn('application-client', values)

    def test_vault_authorized_operator_and_recovery_stay_outside_connected_runtime(self):
        page = (DOCS / "03-deployment/stage-06-secrets/step-1b-vault-vm.md").read_text(encoding="utf-8")
        external = named_members(page, "Ungrouped")
        self.assertIn("Authorized operator · Manual initialization / unseal", external)
        self.assertIn("Independent share and backup custody", external)
        runtime = named_members(page, "vault-1 / dedicated VM")
        self.assertIn("Vault installed / initially sealed", runtime)
        self.assertIn("OS disk / local Raft data", runtime)
        self.assertNotIn("Independent share and backup custody", runtime)
        self.assertIn(("Authorized operator Manual initialization / unseal", "Verified TLS / authorized bootstrap →",
                       "Vault installed / initially sealed"), relationship_rows(page))

    def test_deployment_and_lab_approval_guides_preserve_workflow_chronology(self):
        cases = [
            ("README.md", "figure-deployment-sequence", "Verify the unnumbered",
             ("Foundation", "Software intake", "Cryptographic trust", "Protected logging", "Kubernetes",
              "Identity", "Secrets", "Delivery", "Observability", "Development", "Lab environments")),
            ("stage-10-lab-environments/README.md", "figure-request-approval", "Begin with an",
             ("administrator or developer", "Tier 2 request", "Validate the plan", "Tier 0 approves")),
        ]
        for path, anchor, end, steps in cases:
            with self.subTest(document=path):
                page = (DOCS / "03-deployment" / path).read_text(encoding="utf-8")
                sequence = page.split(f'<a id="{anchor}"></a>', 1)[1].split(end, 1)[0]
                positions = [sequence.index(step) for step in steps]
                self.assertEqual(positions, sorted(positions))


if __name__ == "__main__":
    unittest.main()
