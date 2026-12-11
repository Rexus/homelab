"""Architecture abstractions and deployment pictures retain their source contracts."""

import json
import re
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from urllib.parse import urlsplit

import yaml

from tier_repo_test_support import UPSTREAM
from test_tier_diagrams import IDENTITY_SVG, LOGGING_SVG, SIGNAL_SVG


DOCS = UPSTREAM / "docs"
GENERATED = UPSTREAM / "architecture/generated"
DIAGRAMS = DOCS / "08-reference/diagrams"
SVG = "{http://www.w3.org/2000/svg}"
EMBEDS = re.compile(r"\[!\[(?P<alt>[^\]\n]+)\]\((?P<path>[^()\n]+\.svg)\)\]\((?P=path)\)")
IMAGE = re.compile(r"!\[[^\]\n]*\]\((?P<path>[^)\n]+\.svg)\)")
SECTION = re.compile(r'(?m)^<a id="[^"]+"></a>[ \t]*$')
PLACEMENT = re.compile(r"(?m)^\| Scope \| Named elements \|\n\|[^\n]*\|\n((?:\|[^\n]*\|\n)+)")
LINKS = re.compile(r"\[[^\]]+\]\(([^)]+)\)")


def inventory_groups(tier):
    path = UPSTREAM / tier / "ansible/inventory/hosts.yml.example"
    return yaml.safe_load(path.read_text())["all"]["children"]


def guest_names(groups):
    return {name for group in groups.values() for name in (group.get("hosts") or {})}


def guide_section(text, anchor):
    marker = f'<a id="{anchor}"></a>'
    _, found, remainder = text.partition(marker)
    if not found:
        raise AssertionError(f"Missing guide section {anchor}")
    next_section = SECTION.search(remainder)
    return remainder if next_section is None else remainder[:next_section.start()]


def placement(section):
    table = PLACEMENT.search(section)
    if not table:
        raise AssertionError("Missing selected deployment's scope table")
    return table[1]


def guest_occurrences(name, text):
    return len(re.findall(rf"(?<![\w-]){re.escape(name)}(?![\w-])", text))


def svg_labels(svg):
    return "\n".join("".join(element.itertext()) for element in ET.parse(svg).getroot().iter(f"{SVG}text"))


def manifest_views():
    manifest = json.loads((GENERATED / "manifest.json").read_text(encoding="utf-8"))
    return {entry["id"]: entry for entry in manifest["views"]}


class DeploymentViews(unittest.TestCase):
    def test_stage_one_and_operations_share_the_focused_proxy_pair_view(self):
        for relative in (
            "03-deployment/stage-01-software-intake/README.md",
            "05-operations/02-software-intake/README.md",
        ):
            with self.subTest(page=relative):
                self.assert_published_view(DOCS / relative, "controlled-proxy-pair", first=True)

    def assert_published_view(self, document, view_id, *, first=False):
        view = manifest_views()[view_id]
        svg = GENERATED / view["output"]
        embeds = list(EMBEDS.finditer(document.read_text(encoding="utf-8")))
        paths = [(document.parent / embed["path"]).resolve() for embed in embeds]
        if first:
            self.assertTrue(paths, f"No clickable SkyView figure in {document}")
            self.assertEqual(paths[0], svg.resolve(), str(document))
        else:
            self.assertIn(svg.resolve(), paths, str(document))
        self.assertEqual(ET.parse(svg).getroot().get("data-view-id"), view_id)
        return svg

    def assert_reference_link(self, document, asset):
        text = document.read_text(encoding="utf-8")
        links = LINKS.findall(text)
        self.assertIn(asset.resolve(), [(document.parent / link).resolve() for link in links], str(document))
        self.assertNotIn(asset.resolve(), [(document.parent / embed["path"]).resolve()
                                           for embed in IMAGE.finditer(text)], str(document))

    def test_proxy_pair_view_keeps_visible_guest_parts_and_request_layout(self):
        selection_file = UPSTREAM / "scripts/skyview/SoftwareIntakeProxyPair.views.json"
        selection = json.loads(selection_file.read_text(encoding="utf-8"))
        view = next(view for view in selection["views"] if view["id"] == "controlled-proxy-pair")
        layout = {node["element"]: node for node in view["nodes"]}
        svg_file = UPSTREAM / "architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg"
        svg = ET.parse(svg_file).getroot()
        self.assertEqual(svg.get("data-view-id"), view["id"])
        rendered = {node.get("data-model"): node for node in svg.iter() if node.get("data-model")}
        relationships = {(edge.get("data-from"), edge.get("data-to")): edge
                         for edge in svg.iter() if edge.get("data-relation")}

        def visible_label(element):
            return " ".join(text.text or "" for text in element.iter("{http://www.w3.org/2000/svg}text"))

        def center_x(node):
            return node["x"] + node["width"] / 2

        vip_id = "HL-PRODUCT-CACHE-LISTENER"
        vip = layout[vip_id]
        clients = layout["HL-PRODUCT-CACHE-CLIENTS"]
        first, second = (layout[f"HL-PRODUCT-CACHE-{slot}"] for slot in (1, 2))
        self.assertIn("Cache VIP", visible_label(rendered[vip_id]))
        self.assertEqual(center_x(vip), center_x(clients))
        self.assertLessEqual(vip["y"] + vip["height"], clients["y"])
        self.assertEqual(center_x(first), center_x(second))
        self.assertLessEqual(first["y"] + first["height"], second["y"])

        for slot in (1, 2):
            with self.subTest(guest=f"cache-{slot}"):
                guest_id = f"HL-PRODUCT-CACHE-{slot}"
                squid_id = f"HL-PRODUCT-SQUID-{slot}"
                volume_id = f"HL-PRODUCT-CACHE-{slot}-DISK"
                self.assertLessEqual(vip["x"] + vip["width"], layout[guest_id]["x"])
                self.assertIn(f"cache-{slot}", visible_label(rendered[guest_id]))
                self.assertIn("Squid", visible_label(rendered[squid_id]))
                self.assertIn("scsi1", visible_label(rendered[volume_id]))
                self.assertIn("/var/spool/squid", visible_label(rendered[volume_id]))
                for child in (squid_id, volume_id):
                    self.assertEqual(layout[child]["parent"], guest_id)
                    self.assertEqual(rendered[child].get("data-parent"), guest_id)

                for label, parent_id in (("keepalived", guest_id), ("Cached content", volume_id)):
                    matching = [identity for identity, node in rendered.items()
                                if node.get("data-parent") == parent_id
                                and label.casefold() in visible_label(node).casefold()]
                    self.assertEqual(len(matching), 1, f"{label} visible under {parent_id}")
                    self.assertEqual(layout[matching[0]]["parent"], parent_id)

                cache_io = relationships[squid_id, volume_id]
                self.assertEqual(cache_io.get("data-kind"), "connection")
                self.assertIn("Cache I/O", visible_label(cache_io))


    def test_trust_guides_show_focused_views_and_keep_qualification_details(self):
        cryptography = "08-reference/capabilities/08-cryptography"
        cases = (
            ("03-deployment/stage-02-trust/procedures/pkcs11-remoting.md", "hsm-client-path",
             "pkcs11-provider-placement.svg"),
            (f"{cryptography}/04-usb-hsm.md", "usb-hsm-internals", "usb-key-service-context.svg"),
            ("08-reference/capabilities/04-hosting/01-runtime.md", "runtime-service-trust",
             "boot-integrity-key-protection.svg"),
        )
        for guide, view_id, reference in cases:
            with self.subTest(guide=guide):
                document = DOCS / guide
                self.assert_published_view(document, view_id)
                self.assert_reference_link(document, DIAGRAMS / reference)
        certificate_authority = DOCS / f"{cryptography}/01-certificate-authority.md"
        self.assert_published_view(certificate_authority, "offline-ca-ceremony")
        exchange = guide_section(certificate_authority.read_text(encoding="utf-8"), "reference-what-leaves-the-offline-root")
        self.assertIn("Private root key stays offline", exchange)
        self.assertIn("Public certificates / signed CRLs", exchange)

    def test_usb_hsm_offline_custody_is_outside_the_tier_boundary(self):
        sidecar = UPSTREAM / "scripts/skyview/HomelabUsbHsm.views.json"
        view = next(item for item in json.loads(sidecar.read_text(encoding="utf-8"))["views"]
                    if item["id"] == "usb-hsm-internals")
        boundaries = {item["id"]: item for item in view["boundaries"]}
        tier = boundaries["tier-0"]
        custody = boundaries["independent-custody"]
        self.assertFalse(custody.get("parent"))
        self.assertTrue(custody["x"] >= tier["x"] + tier["width"] or
                        custody["y"] >= tier["y"] + tier["height"])

        published = UPSTREAM / "architecture/generated/trust/HomelabUsbHsm.svg"
        elements = list(ET.parse(published).getroot().iter())
        node = next(element for element in elements if element.get("data-model") == "HL-USB-HSM-RECOVERY")
        self.assertEqual(node.get("data-parent"), custody["id"])
        for relation in ("HL-USB-HSM-INDEPENDENT-RECOVERY", "HL-USB-HSM-API-RECOVERY"):
            edge = next(element for element in elements if element.get("data-relation") == relation)
            self.assertEqual(edge.get("data-kind"), "dependency")
            self.assertEqual(edge.get("data-to"), node.get("data-model"))


    def test_trust_reference_scopes_keep_custody_outside_connected_runtimes(self):
        capability = DOCS / "08-reference/capabilities/08-cryptography"
        cases = (
            (capability / "01-certificate-authority.md", "Offline root CA"),
            (capability / "06-vault-seal.md", "Offline recovery custody"),
            (capability / "README.md", "Offline root / recovery custody"),
            (DOCS / "03-deployment/stage-02-trust/step-1b-usb-hsm.md", "Offline recovery custody"),
            (DOCS / "03-deployment/stage-06-secrets/step-11b-openbao.md", "Independent snapshots / original shares"),
            (DOCS / "03-deployment/stage-06-secrets/step-1b-vault-vm.md", "Independent share and backup custody"),
        )
        for document, custody in cases:
            with self.subTest(guide=document):
                text = document.read_text(encoding="utf-8")
                self.assertRegex(text, rf"(?m)^\| Ungrouped \|[^\n]*{re.escape(custody)}")

    def test_logging_layout_separates_intake_nas_backup_and_offline_custody(self):
        svg = ET.parse(LOGGING_SVG).getroot()
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        nodes = {element.get('id'): element for element in svg.iter() if element.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}

        def ancestors(node):
            result = []
            while node in parents:
                node = parents[node]
                if node.get('id'):
                    result.append(node.get('id'))
            return result

        def rect(name):
            shape = nodes[name].find('svg:rect', namespace)
            return {key: float(shape.get(key)) for key in ('x', 'y', 'width', 'height')}

        receiver, nas, backup = map(rect, ('Receiver', 'NAS', 'RecoveryHost'))
        self.assertLess(receiver['x'] + receiver['width'], nas['x'])
        self.assertLess(nas['x'] + nas['width'], backup['x'])
        self.assertEqual(ancestors(nodes['Producers']), [])
        producer, owner = map(rect, ('Producers', 'T0'))
        self.assertLess(producer['x'] + producer['width'], owner['x'])
        self.assertIn('Pipeline', ancestors(nodes['Receiver']))
        self.assertIn('Receiver', ancestors(nodes['Local']))
        self.assertIn('NAS', ancestors(nodes['Chunks']))
        self.assertIn('NAS', ancestors(nodes['Snapshots']))
        self.assertIn('RecoveryHost', ancestors(nodes['Copy']))
        self.assertNotIn('NAS', ancestors(nodes['RecoveryHost']))
        self.assertIn('T0', ancestors(nodes['Recovery']))
        self.assertNotIn('Pipeline', ancestors(nodes['Recovery']))
        self.assertNotIn('Watchdog', nodes)
        self.assertEqual(nodes['NAS'].get('class'), 'data')
        online, offline = map(rect, ('Pipeline', 'Recovery'))
        self.assertGreater(offline['y'], online['y'] + online['height'])
        paths = {(path.get('data-from'), path.get('data-to')): path
                 for path in svg.findall('.//svg:path[@data-from]', namespace)}
        self.assertEqual(set(paths), {
            ('Producers', 'Log'), ('Log', 'Local'), ('Receiver', 'Chunks'),
            ('Chunks', 'Snapshots'), ('Pull', 'Chunks'), ('Pull', 'Copy'),
            ('Copy', 'Kit'),
        })
        self.assertIn('manual', paths['Copy', 'Kit'].get('class').split())
        document = DOCS / "05-operations/06-resilience/protected-logging.md"
        self.assert_published_view(document, "protected-logging-reference-path", first=True)
        self.assert_reference_link(document, LOGGING_SVG)
        health = guide_section(document.read_text(encoding="utf-8"), "reference-how-is-logging-health-checked")
        interactions = (
            "**Checkpoint job → External watchdog** — Checkpoint success ping",
            "**Independent backup job → NAS archive** — Read and verify checkpoint with read-only access",
            "**Independent backup job → External watchdog** — Backup success ping",
        )
        for interaction in interactions:
            self.assertIn(interaction, health)
        positions = [health.index(interaction) for interaction in interactions]
        self.assertEqual(positions, sorted(positions))


    def test_identity_networks_namespace_and_incoming_rule_have_distinct_scopes(self):
        text = (DOCS / "08-reference/capabilities/09-identity/README.md").read_text(encoding="utf-8")
        labels = placement(text)
        self.assertRegex(labels, r"(?m)^\| Ungrouped \|[^\n]*Incoming access rule")
        self.assertRegex(labels, r"(?m)^\| Tier 0 › Identity Services › Tier 0 Kubernetes / control_cluster \|[^\n]*Ingress")
        self.assertRegex(labels, r"(?m)^\| Tier 0 › Identity Services › Tier 0 Kubernetes / control_cluster › IdP Namespace \|[^\n]*IdP state")
        self.assertRegex(labels, r"(?m)^\| Tier 0 › Identity Services › Identity Network / identity › Directory Services \|[^\n]*Directory primary")
        self.assertIn("| Incoming access rule · Approved HTTPS sign-in | Governs HTTPS ⇢ | HTTPS sign-in · Ingress |", text)
        self.assertNotIn("Identity service networks", labels)

    def test_identity_operations_storage_and_offline_custody_have_fixed_vertical_placement(self):
        svg = ET.parse(IDENTITY_SVG).getroot()
        namespace = {'svg': 'http://www.w3.org/2000/svg'}
        nodes = {element.get('id'): element for element in svg.iter() if element.get('id')}
        parents = {child: parent for parent in svg.iter() for child in parent}

        def ancestors(node):
            result = []
            while node in parents:
                node = parents[node]
                if node.get('id'):
                    result.append(node.get('id'))
            return result

        def rect(name):
            shape = nodes[name].find('svg:rect', namespace)
            return {key: float(shape.get(key)) for key in ('x', 'y', 'width', 'height')}

        self.assertEqual(ancestors(nodes['NetworkRule']), [])
        self.assertIn('Cluster', ancestors(nodes['Ingress']))
        self.assertIn('IdPNamespace', ancestors(nodes['Data']))
        self.assertIn('IdPNamespace', ancestors(nodes['Service']))
        self.assertNotIn('Cluster', ancestors(nodes['Directory']))
        self.assertIn('T0', ancestors(nodes['Recovery']))
        self.assertNotIn('IdentityServices', ancestors(nodes['Recovery']))
        app, recovery, online, owner = map(rect, ('IdP', 'Recovery', 'IdentityServices', 'T0'))
        data_path = nodes['Data'].find('svg:path', namespace).get('d')
        coordinates = [float(value) for value in re.findall(r'-?\d+(?:\.\d+)?', data_path)]
        self.assertGreater(min(coordinates[1::2]), app['y'] + app['height'])
        self.assertEqual((min(coordinates[::2]) + max(coordinates[::2])) / 2,
                         app['x'] + app['width'] / 2)
        self.assertGreater(recovery['y'], online['y'] + online['height'])
        self.assertEqual(recovery['x'], online['x'])
        self.assertEqual(recovery['width'], online['width'])
        self.assertLess(recovery['y'] + recovery['height'], owner['y'] + owner['height'])
        association = svg.find(".//svg:path[@data-from='NetworkRule']", namespace)
        self.assertEqual(association.get('data-to'), 'Ingress')
        self.assertIn('association', association.get('class').split())
        endpoints = yaml.safe_load((UPSTREAM / 'tier-0/ansible/group_vars/control_applications.yml.example').read_text())
        urls = endpoints['control_applications_ldap_url'].split()
        members = [urlsplit(url).hostname.split('.')[0] for url in urls]
        for target, name in zip(('Primary', 'Replica'), members):
            self.assertIn(name, ''.join(nodes[target].itertext()))
            self.assertIsNotNone(svg.find(f".//svg:path[@data-from='IdP'][@data-to='{target}']", namespace))
        self.assertEqual(len(urls), 2)
        for source, target in (('Ingress', 'Service'), ('Service', 'IdP')):
            self.assertIsNotNone(svg.find(f".//svg:path[@data-from='{source}'][@data-to='{target}']", namespace))
        document = DOCS / "03-deployment/stage-05-identity/README.md"
        self.assert_reference_link(document, IDENTITY_SVG)
        self.assert_published_view(document, "identity-reference-deployment")
        offline_ids = {element.get('id') for element in nodes['Recovery'].iter() if element.get('id')}
        for path in svg.findall('.//svg:path[@data-from]', namespace):
            self.assertNotIn(path.get('data-from'), offline_ids)
            self.assertNotIn(path.get('data-to'), offline_ids)

    def test_secrets_view_counts_independent_product_components(self):
        role = UPSTREAM / "tier-0/ansible/roles/control_applications"
        defaults = yaml.safe_load((role / "defaults/main.yml").read_text())
        values = (role / "templates/netbox-values.yml.j2").read_text()
        web = re.search(r"(?m)^replicaCount: (\d+)$", values)[1]
        worker = re.search(r"(?ms)^worker:\n.*?^  replicaCount: (\d+)$", values)[1]
        document = DOCS / "03-deployment/stage-06-secrets/README.md"
        self.assert_published_view(document, "control-application-reference", first=True)
        reference = DIAGRAMS / "control-applications-placement.svg"
        self.assert_reference_link(document, reference)
        code = reference.read_text(encoding="utf-8")
        self.assertIn(f"netbox web x{web} / worker x{worker}", code)
        self.assertIn(f'vault x{defaults["control_applications_vault_replicas"]}', code)
        self.assertIn(f'netbox-db x{defaults["control_applications_database_instances"]}', code)
        node = ET.fromstring(code).find(".//{http://www.w3.org/2000/svg}g[@id='Added']")
        self.assertEqual(node.get('class'), 'group')


    def test_operating_references_account_for_owned_guest_names(self):
        cases = (
            ("01-hosting/kubernetes-and-labs.md", "reference-kubernetes-and-lab-operations", "tier-0",
             ("talos_control_plane", "cluster_endpoint")),
            ("05-delivery.md", "reference-delivery-and-development-operations", "tier-1", ("development_data",)),
            ("06-resilience/observability.md", "reference-how-are-dedicated-vms-reconciled", "tier-1", ("observability",)),
        )
        for relative, anchor, tier, selected in cases:
            with self.subTest(page=relative):
                document = DOCS / "05-operations" / relative
                labels = placement(guide_section(document.read_text(encoding="utf-8"), anchor))
                groups = inventory_groups(tier)
                for name in guest_names({group: groups[group] for group in selected}):
                    self.assertEqual(guest_occurrences(name, labels), 1, name)

        intake = DOCS / "05-operations/02-software-intake/verified-publication.md"
        software = self.assert_published_view(intake, "verified-software-publication", first=True)
        self.assertIn("intake-1", svg_labels(software))
        logging = DOCS / "05-operations/06-resilience/protected-logging.md"
        receiver = self.assert_published_view(logging, "protected-logging-reference-path", first=True)
        self.assertIn("log-1", svg_labels(receiver))
        crypto = DOCS / "05-operations/03-cryptography/README.md"
        reference = DIAGRAMS / "cryptography-operations.svg"
        self.assert_reference_link(crypto, reference)
        groups = inventory_groups("tier-0")
        for name in guest_names({group: groups[group] for group in ("issuing_ca", "identity_primary", "identity_replicas")}):
            self.assertEqual(guest_occurrences(name, svg_labels(reference)), 1, name)

    def test_identity_replica_views_match_the_product_defaults(self):
        defaults = yaml.safe_load((UPSTREAM /
            "tier-0/ansible/roles/control_applications/defaults/main.yml").read_text())
        for relative in ("03-deployment/stage-05-identity/README.md", "05-operations/04-identity.md"):
            self.assert_reference_link(DOCS / relative, IDENTITY_SVG)
        labels = svg_labels(IDENTITY_SVG)
        self.assertIn(f'PostgreSQL x{defaults["control_applications_database_instances"]}', labels)
        self.assertIn("control_cluster", labels)
        self.assertIn("Identity Network / identity", labels)
        self.assertIn(f'IdP pods x{defaults["control_applications_keycloak_replicas"]}', labels)
        ingress = (UPSTREAM /
            "tier-0/ansible/roles/control_applications/templates/ingress.yml.j2").read_text(encoding="utf-8")
        self.assertIn("keycloak-http", ingress)
        self.assertIn("keycloak-http", labels)


    def test_operations_capability_entries_show_the_subject_before_tasks(self):
        cases = (
            ("01-hosting/kubernetes-and-labs.md", "private-kubernetes-api-endpoint"),
            ("02-software-intake/README.md", "controlled-proxy-pair"),
            ("02-software-intake/verified-publication.md", "verified-software-publication"),
            ("03-cryptography/README.md", "offline-ca-ceremony"),
            ("03-cryptography/certificate-authority.md", "offline-ca-ceremony"),
            ("04-identity.md", "identity-reference-deployment"),
            ("05-delivery.md", "delivery-flux-authority"),
            ("06-resilience/README.md", "authorized-recovery-path"),
            ("06-resilience/protected-logging.md", "protected-logging-reference-path"),
            ("06-resilience/observability.md", "observability-reader-paths"),
            ("06-resilience/recovery/platform.md", "authorized-recovery-path"),
        )
        for relative, view in cases:
            with self.subTest(page=relative):
                document = DOCS / "05-operations" / relative
                self.assert_published_view(document, view)
                page = document.read_text(encoding="utf-8")
                first_figure = EMBEDS.search(page)
                navigation = re.search(r"(?m)^## (?:Contents|Table of contents|Operator tasks|Find a task)\s*$", page)
                if navigation:
                    self.assertLess(first_figure.start(), navigation.start(), str(document))

        for relative, anchor, heading in (
            ("01-hosting/README.md", "reference-hosting-operations", "## Contents"),
            ("06-resilience/backups/postgresql.md", "reference-what-runs-in-the-selected-backup-path", "## Operator tasks"),
            ("06-resilience/backups/gitlab-data.md", "reference-gitlab-data-vm-backups", "## Operator tasks"),
        ):
            with self.subTest(page=relative):
                page = (DOCS / "05-operations" / relative).read_text(encoding="utf-8")
                self.assertTrue(placement(guide_section(page, anchor)))
                self.assertLess(page.index(f'<a id="{anchor}">'), page.index(heading))


    def test_system_architecture_views_use_roles_not_site_guest_keys(self):
        names = set().union(*(guest_names(inventory_groups(f"tier-{tier}")) for tier in range(3)))
        for view_id in ("system-context", "system-overall"):
            view = manifest_views()[view_id]
            labels = svg_labels(GENERATED / view["output"])
            with self.subTest(view=view_id):
                for name in names:
                    self.assertEqual(guest_occurrences(name, labels), 0, name)


    def test_every_deployment_diagram_declares_scope_and_traceable_links(self):
        views = {str((GENERATED / view["output"]).resolve()): view for view in manifest_views().values()}
        checked = 0
        for document in (DOCS / "03-deployment").rglob("*.md"):
            content = document.read_text(encoding="utf-8")
            self.assertEqual(len(IMAGE.findall(content)), len(EMBEDS.findall(content)),
                             f"Every displayed SVG must open its full-size SkyView asset in {document}")
            for figure in EMBEDS.finditer(content):
                with self.subTest(guide=document, figure=figure["path"]):
                    svg = (document.parent / figure["path"]).resolve()
                    self.assertIn(str(svg), views)
                    view = views[str(svg)]
                    self.assertEqual(ET.parse(svg).getroot().get("data-view-id"), view["id"])
                    caption = content[figure.end():].lstrip().split("\n\n", 1)[0]
                    selection = json.loads((UPSTREAM / view["selection"]).read_text(encoding="utf-8"))
                    title = next(entry["title"] for entry in selection["views"] if entry["id"] == view["id"])
                    path = UPSTREAM / view["renderInput"]["path"]
                    route = re.search(r"In SkyView, open \[([^\]]+)\]\(([^)]+)\)\s+and select \*\*(.+?)\*\*\.", caption)
                    self.assertIsNotNone(route, "Include the exact SkyView route below the figure")
                    self.assertTrue(caption[:route.start()].strip(), "Explain what the figure shows before the SkyView route")
                    self.assertEqual(route[1], path.name)
                    self.assertEqual((document.parent / route[2]).resolve(), path.resolve())
                    self.assertEqual(route[3], title)
                    for path in LINKS.findall(caption):
                        if not path.startswith(("https://", "http://", "#")):
                            self.assertTrue((document.parent / path.split("#", 1)[0]).exists(), path)
                    checked += 1
        self.assertTrue(checked, "Expected deployment guides with published SkyView figures")


    def test_deployment_references_account_for_the_selected_starter_hosts(self):
        # Each row expands an actual input/inventory selection, not a second guest catalogue.
        cases = (
            ("stage-03-logging/README.md", "reference-step-2-configure-the-vm-storage-and-dns", "tier-0", "syslog", ("foundation_logging",)),
            ("stage-02-trust/README.md", DIAGRAMS / "stage2-trust.svg", "tier-0", "foundation", ("issuing_ca",)),
            ("stage-02-trust/step-1b-usb-hsm.md", "reference-step-1b-usb-hsm-provider-pool", "tier-0", "hsm", ("hsm_gateways",)),
            ("stage-05-identity/README.md", "reference-expected-outcome-directory-authority", "tier-0", "foundation",
             ("issuing_ca", "identity_primary", "identity_replicas")),
            ("stage-04-kubernetes/README.md", "reference-stage-4-kubernetes", "tier-0", "kubernetes", ("talos_control_plane",)),
            ("stage-06-secrets/step-1b-vault-vm.md", "reference-expected-outcome-dedicated-vault-runtime", "tier-0", "vault", ("vault",)),
            ("stage-08-observability/step-1b-dedicated-vms.md", "reference-expected-outcome-dedicated-signal-hosts", "tier-1", "observability",
             ("observability",)),
            ("stage-07-delivery/README.md", DIAGRAMS / "platform-cluster-runtime.svg", "tier-1", "kubernetes", ("talos_control_plane",)),
            ("stage-09-development/step-1b-source-control-vm.md", "reference-expected-outcome-dedicated-source-control-vm", "tier-1", "development",
             ("development_platform",)),
            ("stage-09-development/step-14b-podman-runner.md", "reference-expected-outcome-general-podman-runner", "tier-1", "podman-runner", ("podman_runner",)),
            ("stage-09-development/step-15b-image-based-linux.md", GENERATED / "software-delivery/BootImagePublication.svg",
             "tier-0", "immutable-template",
             ("immutable_template_builders",)),
            ("stage-07-delivery/procedures/edge-proxy.md", "reference-expected-outcome-edge-pool", "tier-2", "edge", ("edge_load_balancers",)),
            ("stage-10-lab-environments/README.md", "reference-expected-outcome-selected-workload-runtimes", "tier-2", "kubernetes", ("talos_control_plane",)),
            ("stage-10-lab-environments/README.md", "reference-expected-outcome-selected-workload-runtimes", "tier-2", "lab", ("lab",)),
            ("stage-10-lab-environments/README.md", "reference-expected-outcome-selected-workload-runtimes", "tier-0", "infrastructure-runner",
             ("infrastructure_runner",)),
        )
        checked = {}
        for relative, reference, tier, setup, group_names in cases:
            with self.subTest(document=relative, setup=setup):
                document = DOCS / "03-deployment" / relative
                if isinstance(reference, Path):
                    if reference.is_relative_to(GENERATED):
                        self.assert_published_view(document, ET.parse(reference).getroot().get("data-view-id"))
                    else:
                        self.assert_reference_link(document, reference)
                    labels = svg_labels(reference)
                else:
                    section = guide_section(document.read_text(encoding="utf-8"), reference)
                    labels = placement(section)
                groups = inventory_groups(tier)
                hosts = guest_names({name: groups[name] for name in group_names})
                directory = guest_names({name: groups[name] for name in group_names if name.startswith("identity_")})
                inputs = (UPSTREAM / tier / f"terraform/deployments/{setup}/terraform.tfvars.example").read_text(encoding="utf-8")
                self.assertTrue(hosts)
                self.assertIn(f"Tier {tier[-1]}", labels)
                for name in hosts:
                    # Stage 2 creates the issuer. Stage 5 selects the commented FreeIPA pair.
                    staged = r"#\s*" if relative.startswith("stage-05-identity/") and name in directory else ""
                    self.assertRegex(inputs, rf'(?m)^\s*{staged}(?:"{re.escape(name)}"|{re.escape(name)})\s*=\s*\{{')
                    self.assertEqual(guest_occurrences(name, labels), 1, name)
                _, expected = checked.setdefault((relative, reference), (labels, set()))
                expected.update(hosts)

        all_hosts = set().union(*(guest_names({name: group for name, group in inventory_groups(f"tier-{tier}").items()
                                             if name != "hypervisors"}) for tier in range(3)))
        for (relative, _), (labels, selected) in checked.items():
            documented = {name for name in all_hosts if guest_occurrences(name, labels)}
            self.assertEqual(documented, selected, relative)

    def test_application_installers_are_not_confused_with_owned_gitops_starters(self):
        cases = [
            ("stage-04-kubernetes", "tier-0", "cluster-platform", "infrastructure/cni"),
            ("stage-05-identity", "tier-0", "control-applications", "applications/keycloak"),
            ("stage-06-secrets", "tier-0", "control-applications", "applications/vault"),
            ("stage-07-delivery", "tier-1", "delivery-platform", "platform/artifact-registry"),
            ("stage-08-observability", "tier-1", "observability-platform", "platform/observability"),
            ("stage-09-development", "tier-1", "development-platform", "platform/source-control"),
            ("stage-10-lab-environments", "tier-2", "lab-environment", ""),
        ]
        for stage, tier, recipe, relative in cases:
            stage_docs = "\n".join(path.read_text() for path in (DOCS / "03-deployment" / stage).rglob('*.md'))
            self.assertIn(f"ansible/playbooks/deployment/{recipe}.yml", stage_docs, stage)
            self.assertTrue((UPSTREAM / tier / f"ansible/playbooks/deployment/{recipe}.yml").is_file())
            starter = UPSTREAM / tier / f"clusters/tier{tier[-1]}" / relative
            config = yaml.safe_load((starter / "kustomization.yaml").read_text())
            self.assertFalse(config.get("resources"), starter)


    def test_cluster_logging_reference_matches_tier_owned_node_streams(self):
        inputs = yaml.safe_load((UPSTREAM / "tier-0/ansible/group_vars/cluster_security_logging.yml.example").read_text())
        document = (DOCS / "03-deployment/stage-04-kubernetes/README.md").read_text(encoding="utf-8")
        reference = guide_section(document, "reference-step-14-enroll-and-install-protected-node-collection")
        labels = placement(reference)
        nodes = inputs["cluster_security_logging_nodes"]
        self.assertEqual({node["name"] for node in nodes},
                         set(inventory_groups("tier-0")["talos_control_plane"]["hosts"]))
        for node in nodes:
            self.assertEqual(guest_occurrences(f'security-log-{node["stream"]}', labels), 1)
        for expected in ("Existing log-1", "mTLS"):
            self.assertIn(expected, reference)
        self.assertIn('collectors do not replicate queue contents', document)


    def test_observability_references_account_for_selected_native_releases_and_counts(self):
        from test_tier_observability_platform import ROLE, platform_inputs, render_template
        inputs = platform_inputs()
        releases = yaml.safe_load(render_template(ROLE, 'releases.yml.j2', inputs))
        guide = DOCS / "03-deployment/stage-08-observability/README.md"
        text = guide.read_text(encoding="utf-8")
        selected = placement(guide_section(text, "reference-expected-outcome-signal-and-query-services"))
        for release in releases:
            self.assertIn(release["name"], selected, release["name"])
        expected_counts = {
            'otel-gateway': 'observability_gateway_replicas',
            'data-prepper': 'observability_prepper_replicas',
            'opensearch': 'observability_search_replicas',
        }
        self.assert_published_view(guide, "observability-signal-paths", first=True)
        self.assert_reference_link(guide, SIGNAL_SVG)
        svg = ET.parse(SIGNAL_SVG).getroot()
        for name, key in expected_counts.items():
            match = next(node for node in svg.iter() if node.get("data-replicas") and name in "".join(node.itertext()))
            self.assertEqual(int(match.get("data-replicas")), inputs[key])
        self.assert_published_view(guide, "observability-approved-side-paths")
        bridge = placement(guide_section(text, "reference-step-13-extend-infrastructure-collection"))
        self.assertRegex(bridge, r"(?m)^\| Tier 0[^\n]*Allowlisted metric bridge")

if __name__ == "__main__":
    unittest.main()
