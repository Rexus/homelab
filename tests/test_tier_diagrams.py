"""SkyView guide routing, native relationships, and retained reference diagrams."""

import hashlib
import json
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET

import yaml

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


PALETTE = "reference/diagrams/palette.json"
IDENTITY_SVG = UPSTREAM / "docs/reference/diagrams/identity-operations.svg"
LOGGING_SVG = UPSTREAM / "docs/reference/diagrams/protected-logging.svg"
LOGGING_ROUTING_SVGS = tuple(UPSTREAM / f"docs/reference/diagrams/{name}.svg"
                           for name in ("logging-receivers", "logging-sender-routing", "logging-shared-endpoint"))
LAB_SVG = UPSTREAM / "docs/reference/diagrams/lab-ownership.svg"
INTAKE_SVG = UPSTREAM / "docs/reference/diagrams/verified-intake-placement.svg"
SECRETS_SVG = UPSTREAM / "docs/reference/diagrams/secrets-context.svg"
BACKUP_SVG = UPSTREAM / "docs/reference/diagrams/backup-recovery-context.svg"
CRYPTO_SVG = UPSTREAM / "docs/reference/diagrams/cryptography-operations.svg"
TRUST_SVG = UPSTREAM / "docs/reference/diagrams/stage2-trust.svg"
USB_SVG = UPSTREAM / "docs/reference/diagrams/usb-key-service-context.svg"
CA_SVG = UPSTREAM / "docs/reference/diagrams/certificate-authority-operations.svg"
RUNNER_SVG = UPSTREAM / "docs/reference/diagrams/infrastructure-runner-placement.svg"
TELEMETRY_SVG = UPSTREAM / "docs/reference/diagrams/workload-telemetry-placement.svg"
REFERENCE_SVG = UPSTREAM / "docs/reference/diagrams/reference-platform-placement.svg"
RUNTIME_SVG = UPSTREAM / "docs/reference/diagrams/hosting-runtime-placement.svg"
BOOT_SVG = UPSTREAM / "docs/reference/diagrams/boot-integrity-key-protection.svg"
OBSERVABILITY_SVG = UPSTREAM / "docs/reference/diagrams/observability-capabilities.svg"
CONTROL_SVG = UPSTREAM / "docs/reference/diagrams/control-applications-placement.svg"
OBSERVABILITY_OPERATIONS_SVG = UPSTREAM / "docs/reference/diagrams/observability-operations.svg"
AVAILABILITY_SVG = UPSTREAM / "docs/reference/diagrams/availability-cases.svg"
PLATFORM_SVG = UPSTREAM / "docs/reference/diagrams/platform-cluster-runtime.svg"
FLUX_OWNERSHIP_SVG = UPSTREAM / "docs/reference/diagrams/tier1-flux-ownership.svg"
PKCS11_SVG = UPSTREAM / "docs/reference/diagrams/pkcs11-provider-placement.svg"
SIGNAL_SVG = UPSTREAM / "docs/reference/diagrams/signal-pipelines.svg"
K8S_PLATFORM_SVG = UPSTREAM / "docs/reference/diagrams/kubernetes-platform.svg"
PLACEMENT_SVGS = (IDENTITY_SVG, LOGGING_SVG, LAB_SVG, INTAKE_SVG, SECRETS_SVG,
                  BACKUP_SVG, CRYPTO_SVG, TRUST_SVG, USB_SVG, CA_SVG, RUNNER_SVG, TELEMETRY_SVG, REFERENCE_SVG,
                  RUNTIME_SVG, BOOT_SVG, OBSERVABILITY_SVG, CONTROL_SVG, OBSERVABILITY_OPERATIONS_SVG, AVAILABILITY_SVG,
                  PLATFORM_SVG, FLUX_OWNERSHIP_SVG, PKCS11_SVG, SIGNAL_SVG, K8S_PLATFORM_SVG,
                  *LOGGING_ROUTING_SVGS)
FIGURES = re.compile(r"```mermaid\n(.*?)```|!\[[^\]]+\]\(([^)#]+\.svg)\)", re.DOTALL)


def diagrams(document):
    return re.findall(r"```mermaid\n(.*?)```", document.read_text(encoding="utf-8"), re.DOTALL)


def figure_sources(document):
    return [match[1] if match[1] is not None else (document.parent / match[2]).read_text(encoding="utf-8")
            for match in FIGURES.finditer(document.read_text(encoding="utf-8"))
            if match[1] is not None or not match[2].startswith(("https://", "http://"))]


def deployment_successions(index):
    """Follow the first figure in either the source or the generated deployment index."""
    overview = ET.fromstring(figure_sources(index)[0])
    if overview.get("data-view-id") != "deployment-reference-order":
        raise AssertionError(f"{index}: expected the commissioning order as the first figure")
    return {(edge.attrib["data-from"].rsplit("::", 1)[-1],
             edge.attrib["data-to"].rsplit("::", 1)[-1])
            for edge in overview.iter() if edge.get("data-kind") == "succession"}


def luminance(colour):
    channels = [int(colour[index:index + 2], 16) / 255 for index in (1, 3, 5)]
    linear = [value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4
              for value in channels]
    return sum(value * weight for value, weight in zip(linear, (0.2126, 0.7152, 0.0722)))


def contrast(first, second):
    light, dark = sorted((luminance(first), luminance(second)), reverse=True)
    return (light + 0.05) / (dark + 0.05)


SVG_NS = "{http://www.w3.org/2000/svg}"
PUBLISHED = UPSTREAM / "architecture/generated"


def published_view(path):
    return ET.parse(PUBLISHED / path).getroot()


def visible_labels(svg):
    return " ".join("".join(node.itertext()) for node in svg.iter(SVG_NS + "text"))


def relationship(svg, identity):
    relations = [item for item in svg.iter() if item.get("data-relation") == identity]
    if len(relations) != 1:
        raise AssertionError(f"{identity}: expected one rendered relationship, found {len(relations)}")
    item = relations[0]
    return item.get("data-kind"), item.get("data-from"), item.get("data-to")


def view_paths(document, published_root):
    paths = []
    for figure in FIGURES.finditer(document.read_text(encoding="utf-8")):
        if figure[2]:
            target = (document.parent / figure[2]).resolve()
            if target.is_relative_to(published_root.resolve()):
                paths.append(target.relative_to(published_root.resolve()))
    return paths


class DiagramConventions(TierRepositoryTestCase):
    def test_capability_overviews_show_their_result_before_task_navigation(self):
        for folder in ('10-delivery', '11-operations'):
            for page in (UPSTREAM / 'docs/reference/capabilities' / folder).glob('*.md'):
                source = page.read_text()
                figure = FIGURES.search(source)
                contents = re.search(r'^## (?:Table of contents|Contents)', source, re.M)
                if figure and contents:
                    self.assertLess(figure.start(), contents.start(), str(page))

    def test_published_views_keep_stable_identities_and_descriptions(self):
        manifest = json.loads((PUBLISHED / "manifest.json").read_text(encoding="utf-8"))
        self.assertTrue(manifest["views"])
        for entry in manifest["views"]:
            with self.subTest(view=entry["id"]):
                svg = published_view(entry["output"])
                self.assertEqual(svg.get("data-view-id"), entry["id"])
                title = svg.find(SVG_NS + "title")
                self.assertIsNotNone(title)
                self.assertTrue(title.text.strip())
                model_nodes = [item for item in svg.iter() if item.get("data-model")]
                identities = [item.get("data-model") for item in model_nodes]
                self.assertTrue(identities)
                self.assertEqual(len(identities), len(set(identities)))
                for item in model_nodes:
                    label = item.find(SVG_NS + "title")
                    self.assertIsNotNone(label, str(item.attrib))
                    self.assertTrue(label.text.strip())

    def test_generated_guides_copy_the_registered_skyview_embeds(self):
        self.generate("--repo", "architecture")
        source = UPSTREAM / "docs"
        generated = self.root / "verify-architecture/docs/auto-docs"
        target = generated / "architecture/generated"
        manifest = json.loads((PUBLISHED / "manifest.json").read_text(encoding="utf-8"))
        expected = {Path(view["output"]) for view in manifest["views"]}
        documented = set()
        for guide in source.rglob("*.md"):
            relative = guide.relative_to(source)
            source_paths = view_paths(guide, PUBLISHED)
            copied_paths = view_paths(generated / relative, target)
            self.assertEqual(copied_paths, source_paths, str(relative))
            documented.update(source_paths)
        self.assertEqual(documented, expected)
        for relative in expected:
            self.assertEqual((target / relative).read_bytes(), (PUBLISHED / relative).read_bytes(),
                             str(relative))

    def test_native_overview_keeps_tier_order_and_independent_custody(self):
        svg = published_view("HomelabSystemOverall.svg")
        tiers = [next(node for node in svg.iter() if node.get("data-boundary") == f"tier-{tier}")
                 for tier in (2, 1, 0)]
        self.assertTrue(all(node.get("data-boundary-kind") == "tier" for node in tiers))
        rectangles = [node.find(SVG_NS + "rect") for node in tiers]
        for upper, lower in zip(rectangles, rectangles[1:]):
            self.assertLess(float(upper.get("y")), float(lower.get("y")))
        custody = next(node for node in svg.iter() if node.get("data-model") == "HL-CUSTODY")
        self.assertFalse(custody.get("data-parent"))
        for tier, identity in zip((2, 1, 0), ("HL-KAAS-LAB", "HL-KAAS-SERVICES", "HL-KAAS-CONTROL")):
            member = next(node for node in svg.iter() if node.get("data-model") == identity)
            self.assertEqual(member.get("data-parent"), f"tier-{tier}")

    def test_system_overall_keeps_cloud_responsibilities_and_context_visible(self):
        svg = published_view("HomelabSystemOverall.svg")
        self.assertEqual(svg.get("data-view-id"), "system-overall")
        self.assertEqual(svg.findtext(SVG_NS + "title"), "Homelab | System overall — private cloud architecture")
        frames = {node.get("data-boundary"): node for node in svg.iter() if node.get("data-boundary")}
        cards = {node.get("data-model"): node.get("data-parent") for node in svg.iter() if node.get("data-model")}
        groups = {
            "engineering-basis": ("HL-NIST-BASIS", "HL-OPERATIONAL-PURPOSE"),
            "system-context": ("HL-CLIENTS", "HL-SERVICE-OWNERS", "HL-PUBLISHER", "HL-OPTIONAL-PROVIDER",
                               "HL-ADMIN", "HL-MANAGEMENT", "HL-EXTERNAL-NETWORKS"),
            "tier-2": ("HL-INTAKE", "HL-EDGE", "HL-APPLICATIONS"),
            "tier-1": ("HL-DELIVERY",),
            "tier-0": ("HL-IDENTITY", "HL-TRUST"),
            "cloud-infrastructure": ("HL-PLATFORM", "HL-HARDWARE"),
            "service-management": ("HL-OPERATIONS", "HL-DELEGATED-PROVISIONING"),
            "security-privacy": ("HL-CLOUD-SECURITY", "HL-CLOUD-PRIVACY"),
        }
        for frame, identities in groups.items():
            self.assertIn(frame, frames)
            for identity in identities:
                # More detailed frames can group cards within the same responsibility.
                parent = cards[identity]
                seen = set()
                while parent and parent != frame:
                    self.assertNotIn(parent, seen, identity)
                    seen.add(parent)
                    parent = frames[parent].get("data-parent")
                self.assertEqual(parent, frame, identity)
        self.assertIn("HL-BOOTSTRAP-EXECUTION", cards)
        self.assertIn("HL-SYSTEM", cards)

        rects = {name: node.find(SVG_NS + "rect") for name, node in frames.items()}
        for before, after, axis, size in (
            ("engineering-basis", "tier-2", "y", "height"),
            ("system-context", "tier-2", "x", "width"),
            ("tier-2", "security-privacy", "x", "width"),
            ("tier-0", "cloud-infrastructure", "y", "height"),
        ):
            end = float(rects[before].get(axis)) + float(rects[before].get(size))
            self.assertLessEqual(end, float(rects[after].get(axis)), (before, after))

    def test_system_overall_traces_consumption_purpose_and_resource_providers(self):
        svg = published_view("HomelabSystemOverall.svg")
        for edge, consumer, supplier in (
            ("HL-CLIENT-USE", "HL-CLIENTS", "HL-SYSTEM"),
            ("HL-SCOPED-CAPACITY", "HL-SERVICE-OWNERS", "HL-SYSTEM"),
            ("HL-ADMIN-USE", "HL-ADMIN", "HL-SYSTEM"),
            ("HL-BOOTSTRAP-USE", "HL-MANAGEMENT", "HL-SYSTEM"),
            ("HL-SOURCE-USE", "HL-SYSTEM", "HL-PUBLISHER"),
            ("HL-EXTERNAL-CONTRACT", "HL-SYSTEM", "HL-OPTIONAL-PROVIDER"),
            ("HL-EXTERNAL-TRANSPORT", "HL-SYSTEM", "HL-EXTERNAL-NETWORKS"),
            ("HL-IDEA", "HL-SYSTEM", "HL-OPERATIONAL-PURPOSE"),
            ("HL-NEED-MAINTENANCE", "HL-OPERATIONAL-NEED", "HL-UC-UPDATE"),
            ("HL-UC-GUARDRAIL", "HL-UC-UPDATE", "HL-REQ-TIER0-INDEPENDENCE"),
            ("HL-CLOUD-INTAKE-SCENARIO", "HL-INTAKE", "HL-UC-UPDATE"),
            ("HL-VC-SCENARIO", "HL-VC-TIER0-INDEPENDENCE", "HL-UC-UPDATE"),
            ("HL-VALIDATION-INDEPENDENCE", "HL-VALIDATION-PLAN", "HL-VC-TIER0-INDEPENDENCE"),
            ("HL-VALIDATION-PURPOSE", "HL-VALIDATION-PLAN", "HL-OPERATIONAL-NEED"),
            ("HL-CLOUD-SECURE-BOOTSTRAP", "HL-BOOTSTRAP-EXECUTION", "HL-CLOUD-SECURITY"),
            ("HL-CLOUD-SECURE-DELEGATION", "HL-DELEGATED-PROVISIONING", "HL-CLOUD-SECURITY"),
            ("HL-CLOUD-RECORDS", "HL-OPERATIONS", "HL-CLOUD-PRIVACY"),
            ("HL-NIST-APPLICABILITY", "HL-OPERATIONAL-PURPOSE", "HL-NIST-BASIS"),
            ("HL-PLATFORM-BACKING", "HL-PLATFORM", "HL-HARDWARE"),
            ("HL-RECOVERY-CUSTODY", "HL-OPERATIONS", "HL-CUSTODY"),
        ):
            self.assertEqual(relationship(svg, edge), ("dependency", consumer, supplier), edge)
        for runtime in ("HL-KAAS-LAB", "HL-KAAS-SERVICES", "HL-KAAS-CONTROL"):
            self.assertEqual(relationship(svg, runtime + "-RESOURCES"), ("dependency", runtime, "HL-PLATFORM"))
        for tier, client in ((1, "HL-DELIVERY"), (0, "HL-IDENTITY")):
            self.assertEqual(relationship(svg, f"HL-SUPPLY-TIER{tier}"), ("connection", "HL-INTAKE", client))

    def test_offline_authority_and_independent_health_keep_their_own_boundaries(self):
        offline = published_view("trust/HomelabOfflineCertificateAuthority.svg")
        roots = {item.get("data-model"): item.get("data-parent") for item in offline.iter()
                 if item.get("data-model")}
        self.assertEqual(roots["HL-CA-CEREMONY-ROOT"], "offline-ca-custody")
        self.assertEqual(roots["HL-CA-CEREMONY-INFRASTRUCTURE"], "tier-0-ceremony")
        self.assertEqual(roots["HL-CA-CEREMONY-IDENTITY"], "tier-0-ceremony")
        self.assertEqual(relationship(offline, "HL-CA-CEREMONY-OFFLINE-CSR"),
                         ("flow", "HL-CA-CEREMONY-CUSTODIAN", "HL-CA-CEREMONY-ROOT"))
        self.assertEqual(relationship(offline, "HL-CA-CEREMONY-OFFLINE-RETURN"),
                         ("flow", "HL-CA-CEREMONY-ROOT", "HL-CA-CEREMONY-CUSTODIAN"))
        telemetry = ET.parse(OBSERVABILITY_SVG).getroot()
        nodes = {node.get("id"): node for node in telemetry.iter() if node.get("id")}
        parents = {child: parent for parent in telemetry.iter() for child in parent}
        self.assertIs(parents[nodes["Evidence"]], nodes["T0"])
        self.assertIs(parents[nodes["Critical"]], nodes["T0"])
        self.assertIs(parents[nodes["Cluster"]], nodes["T1"])

    def test_queries_enter_from_readers_and_alerts_retain_real_flow(self):
        reader = published_view("trust-and-evidence/ObservabilityReaderPaths.svg")
        for identity, source, target in (
            ("R1", "METRICREADER", "GRAFANA"),
            ("R2", "SEARCHREADER", "DASH"),
            ("R7", "DIAG", "NETDATA1"),
            ("R8", "DIAG", "NETDATA2"),
        ):
            self.assertEqual(relationship(reader, "HL-OBS-READ-" + identity),
                             ("dependency", "HL-OBS-READ-" + source, "HL-OBS-READ-" + target))
        health = published_view("trust-and-evidence/IndependentHealthRuntime.svg")
        self.assertEqual(relationship(health, "HL-OPS-HEALTH-R4"),
                         ("flow", "HL-OPS-HEALTH-HEART", "HL-OPS-HEALTH-OBSERVER"))
        self.assertEqual(relationship(health, "HL-OPS-HEALTH-R6"),
                         ("flow", "HL-OPS-HEALTH-OBSERVER", "HL-OPS-HEALTH-OPERATOR"))
        observer = next(item for item in health.iter() if item.get("data-model") == "HL-OPS-HEALTH-OBSERVER")
        self.assertFalse(observer.get("data-parent"))

    def test_directory_peers_are_outside_control_kaas_and_keep_replication(self):
        identity = published_view("control-services/IdentityReferenceDeployment.svg")
        parents = {item.get("data-model"): item.get("data-parent") for item in identity.iter()
                   if item.get("data-model")}
        self.assertEqual(parents["HL-IDENTITY-REFERENCE-PRIMARY"], "directory")
        self.assertEqual(parents["HL-IDENTITY-REFERENCE-REPLICA"], "directory")
        self.assertEqual(parents["HL-IDENTITY-REFERENCE-IDP"], "control")
        self.assertEqual(parents["HL-IDENTITY-REFERENCE-DB"], "control")
        self.assertEqual(relationship(identity, "HL-IDENTITY-REFERENCE-REPLICATION"),
                         ("connection", "HL-IDENTITY-REFERENCE-PRIMARY", "HL-IDENTITY-REFERENCE-REPLICA"))
        control = ET.parse(CONTROL_SVG).getroot()
        nodes = {node.get("id"): node for node in control.iter() if node.get("id")}
        heights = [float(nodes[name].find(SVG_NS + "rect").get("y"))
                   for name in ("IdentityNetwork", "ManagementNetwork", "CryptoNetwork")]
        self.assertEqual(heights, sorted(heights))
        self.assertIn("idm-1 / idm-2", "".join(nodes["Identity"].itertext()))
        federation = ET.parse(IDENTITY_SVG).getroot()
        replication = federation.find(f".//{SVG_NS}path[@data-from='Primary'][@data-to='Replica']")
        self.assertIn("bidirectional", replication.get("class").split())

    def test_issuer_streams_match_stage_three_sources_and_receiver(self):
        guide = (UPSTREAM / "docs/deployment/stage-03-logging/README.md").read_text()
        catalog = next(yaml.safe_load(block)["logging_producer_hosts"]
                       for block in re.findall(r"```yaml\n(.*?)```", guide, re.S)
                       if "logging_producer_hosts:" in block)
        view = published_view("trust-and-evidence/ProtectedLoggingProducer.svg")
        cards = {node.get("data-model"): node for node in view.iter() if node.get("data-model")}
        streams = {stream["input"]: stream["name"] for stream in catalog["ca-1"]["streams"]}
        self.assertEqual(len(catalog["ca-1"]["streams"]), 2)
        self.assertIn("log-1", catalog)
        self.assertIn("log-1", visible_labels(cards["HL-OPS-LOG-VM"]))
        for key, mode, source in (("OS", "journal", "JOURNAL"), ("AUDIT", "files", "AUDIT")):
            sender = f"HL-ISSUER-PRODUCT-{key}-STREAM"
            self.assertIn(streams[mode], visible_labels(cards[sender]).split())
            self.assertEqual(relationship(view, f"HL-PL-READ-{source}"),
                             ("dependency", sender, f"HL-ISSUER-PRODUCT-{source}"))
            self.assertEqual(relationship(view, f"HL-PL-{key}-TLS"),
                             ("dependency", sender, "HL-OPS-LOG-SYSLOG-NG"))
        self.assertEqual(relationship(view, "HL-PL-ACCEPT"),
                         ("dependency", "HL-OPS-LOG-SYSLOG-NG", "HL-OPS-LOG-RECORDS-DISK"))

    def test_logging_steps_keep_deployment_boundaries_and_inventory_names(self):
        tier = UPSTREAM / "tier-0"
        inventory = yaml.safe_load((tier / "ansible/inventory/hosts.yml.example").read_text(encoding="utf-8"))
        hosts = inventory["all"]["children"]["foundation_logging"]["hosts"]
        self.assertEqual(len(hosts), 1)
        guest = next(iter(hosts))
        hardware = (tier / "terraform/deployments/syslog/terraform.tfvars.example").read_text(encoding="utf-8")
        self.assertIn(f'  "{guest}" = {{', hardware)
        self.assertIn('interface     = "scsi1"', hardware)
        deployment = published_view("trust-and-evidence/ProtectedLoggingReferencePath.svg")
        labels = visible_labels(deployment)
        self.assertIn(guest, labels)
        self.assertNotIn("log-2", labels)
        self.assertEqual(relationship(deployment, "HL-OPS-LOG-R1"),
                         ("flow", "HL-OPS-LOG-PRODUCERS", "HL-OPS-LOG-HOST"))
        self.assertEqual(relationship(deployment, "HL-OPS-LOG-R2"),
                         ("flow", "HL-OPS-LOG-HOST", "HL-OPS-LOG-DISK"))
        self.assertEqual(relationship(deployment, "HL-OPS-LOG-R3"),
                         ("flow", "HL-OPS-LOG-DISK", "HL-OPS-LOG-NAS"))
        redundant = ET.parse(LOGGING_ROUTING_SVGS[0]).getroot()
        nodes = {node.get("id"): node for node in redundant.iter() if node.get("id")}
        self.assertIn("Proxmox host A", "".join(nodes["PVE1"].itertext()))
        self.assertIn("Proxmox host B", "".join(nodes["PVE2"].itertext()))
        self.assertEqual(nodes["Placement"].get("class"), "deploymentGroup")
        for receiver in ("VM1", "VM2"):
            self.assertIn("management", "".join(nodes[receiver].itertext()))
        self.assertIn(guest, "".join(nodes["VM1"].itertext()))
        self.assertIn("log-2 / optional", "".join(nodes["VM2"].itertext()))
        self.assertIn('# "log-2"', hardware)
        self.assertIn("Project integration", "".join(nodes["Commit"].itertext()))
        alternate = redundant.find(f".//{SVG_NS}path[@data-from='Sources'][@data-to='VM2']")
        self.assertIn("manual", alternate.get("class").split())

    def test_colour_roles_separate_ownership_runtime_traffic_and_custody(self):
        roles = json.loads((UPSTREAM / "docs" / PALETTE).read_text())["roles"]
        distinct = ("tier0", "tier1", "tier2", "zoneEdge", "zoneServices", "zoneControl",
                    "kubernetes", "network", "traffic", "policy", "action", "group", "data", "custody")
        self.assertEqual(len({roles[name]["fill"] for name in distinct}), len(distinct))
        self.assertEqual(roles["data"]["fill"], "#eeeafa")
        self.assertEqual(roles["custody"]["fill"], "#fff2d1")
        self.assertEqual(roles["group"]["fill"], roles["replicas"]["fill"])
        for name in ("group", "deploymentGroup", "replicas"):
            self.assertEqual(roles[name]["stroke-dasharray"], "2 3")
        self.assertNotIn("stroke-dasharray", roles["network"])
        self.assertEqual(roles["traffic"]["fill"], "#d8cbb9")
        self.assertEqual(roles["traffic"]["stroke"], "#83715a")
        self.assertEqual(roles["traffic"]["color"], "#352a1e")
        for key in ("fill", "stroke", "color"):
            shades = [roles[name][key] for name in ("tier2", "tier1", "tier0")]
            for shade in shades:
                channels = [int(shade[index:index + 2], 16) for index in (1, 3, 5)]
                self.assertEqual(len(set(channels)), 1, f"{key}: {shade} must be grayscale")
            self.assertGreater(luminance(shades[0]), luminance(shades[1]), key)
            self.assertGreater(luminance(shades[1]), luminance(shades[2]), key)
        self.assertGreater(luminance(roles["zoneEdge"]["fill"]), luminance(roles["zoneServices"]["fill"]))
        self.assertGreater(luminance(roles["zoneServices"]["fill"]), luminance(roles["zoneControl"]["fill"]))
        identity = ET.parse(IDENTITY_SVG).getroot()
        nodes = {element.get('id'): element for element in identity.iter() if element.get('id')}
        for node, role in (("T0", "tier0"), ("Cluster", "kubernetes"), ("Directory", "network"), ("Ingress", "traffic"),
                           ("NetworkRule", "policy"), ("Pair", "replicas"), ("Data", "data"),
                           ("Recovery", "custody")):
            self.assertEqual(nodes[node].get('class'), role)
        for asset in PLACEMENT_SVGS:
            for selectors, declarations in re.findall(r'(?m)^\s*(\.[\w., ]+)\s*\{([^}]+)\}', asset.read_text()):
                if ',' in selectors:
                    self.assertNotRegex(declarations, r'(?<![\w-])(?:fill|stroke|color):',
                                        f'{asset}: shared resets must preserve semantic colours')
            for role, declarations in re.findall(r'(?m)^\s*\.([\w]+)\s*\{([^}]+)\}', asset.read_text()):
                if role in roles:
                    actual = dict(item.strip().split(':', 1) for item in declarations.split(';') if item.strip())
                    self.assertEqual({key: value.strip() for key, value in actual.items()}, roles[role])

    def test_palette_pairs_are_legible_on_light_and_dark_pages(self):
        palette = json.loads((UPSTREAM / "docs" / PALETTE).read_text())
        for role, style in palette["roles"].items():
            self.assertGreaterEqual(contrast(style["color"], style["fill"]), 4.5, role)
        for background in ("#ffffff", "#0d1117"):
            self.assertGreaterEqual(contrast(palette["links"]["stroke"], background), 3)
        for colour in palette["charts"]["series"]:
            for background in ("#ffffff", "#333333"):
                self.assertGreaterEqual(contrast(colour, background), 3)
        self.assertGreaterEqual(contrast(palette["roles"]["default"]["color"],
                                         palette["links"]["labelBackground"]), 4.5)

    def test_generated_reference_diagrams_keep_their_palette_and_geometry(self):
        self.generate("--repo", "architecture")
        source = UPSTREAM / "docs"
        generated = self.root / "verify-architecture/docs/auto-docs"
        palette = json.loads((source / PALETTE).read_text())
        self.assertEqual((source / PALETTE).read_bytes(), (generated / PALETTE).read_bytes())
        for asset in PLACEMENT_SVGS:
            original = ET.parse(asset).getroot()
            relative = asset.relative_to(source) if asset.is_relative_to(source) else asset.relative_to(UPSTREAM)
            copied = ET.parse(generated / relative).getroot()
            # Hyperlinks follow their owners into the generated collection; graphic semantics,
            # palette and geometry remain identical. Destination validity has its own contract test.
            for tree in (original, copied):
                for anchor in tree.iter("{http://www.w3.org/2000/svg}a"):
                    for key in ("href", "{http://www.w3.org/1999/xlink}href"):
                        if key in anchor.attrib:
                            anchor.set(key, "relocated-owner")
            self.assertEqual(ET.tostring(original), ET.tostring(copied))

    def test_palette_refresh_preserves_edits_and_restores_missing_assets(self):
        self.generate("--repo", "architecture")
        repo = self.root / "verify-architecture"
        relative = "docs/auto-docs/" + PALETTE
        target = repo / relative
        original = target.read_bytes()
        manifest_path = repo / ".generated-files.json"
        manifest = json.loads(manifest_path.read_text())
        self.assertIn(relative, manifest["files"])
        self.assertNotIn(relative, manifest["owned"])
        old_generated = b"{}\n"
        target.write_bytes(old_generated)
        manifest["files"][relative] = hashlib.sha256(old_generated).hexdigest()
        manifest_path.write_text(json.dumps(manifest))
        self.generate("--repo", "architecture", "--refresh")
        self.assertEqual(target.read_bytes(), original)
        local = original.replace(b"#e2f3ed", b"#e3f3ed")
        self.assertNotEqual(local, original)
        target.write_bytes(local)
        self.generate("--repo", "architecture", "--refresh")
        self.assertEqual(target.read_bytes(), local)
        target.unlink()
        self.generate("--repo", "architecture", "--refresh")
        self.assertEqual(target.read_bytes(), original)

    def test_source_and_generated_figures_omit_deployment_allocations(self):
        self.generate("--repo", "architecture")
        roots = (UPSTREAM / "docs", self.root / "verify-architecture/docs/auto-docs",
                 UPSTREAM / "scripts/tier-repos/templates")
        for root in roots:
            for document in root.rglob("*.md"):
                # The allocation reference deliberately illustrates the VMID format.
                if document.name == "vmid-convention.md":
                    continue
                for picture in figure_sources(document):
                    code = visible_labels(ET.fromstring(picture)) if picture.lstrip().startswith("<") else picture
                    self.assertNotRegex(code, r"(?i)\b(?:vm[ _-]?id|guest[ _-]?id)\b", str(document))
                    self.assertNotRegex(code, r"(?i)\bvm:\d+\b", str(document))
                    self.assertNotRegex(code, r"\b\d+(?:\.\d+){3}(?:/\d+)?\b", str(document))
                    self.assertNotRegex(code, r"\b(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}\b", str(document))

    def test_logging_guides_link_to_the_owning_iac(self):
        root = UPSTREAM / "docs/deployment/stage-03-logging"
        recipes = "../../../tier-0/ansible/playbooks/deployment/"
        main = (root / 'README.md').read_text()
        # The concise main route names the real inputs/combined command, then
        # links focused storage/custody procedures instead of repeating recipes.
        for input_name in ('terraform/deployments/syslog/terraform.tfvars', 'ansible/inventory/hosts.yml',
                           'ansible/group_vars/syslog.yml', 'ansible/group_vars/logging_producers.yml'):
            self.assertIn(input_name, main)
            self.assertTrue((UPSTREAM / 'tier-0' / (input_name + '.example')).is_file())
        self.assertIn('bash scripts/deploy.sh syslog\n', main)
        for related in ('step-7a-nas-archive.md', 'procedures/receiver.md', 'procedures/producer-trust.md'):
            self.assertIn(f']({related}', main)
            self.assertTrue((root / related).is_file())
        storage = (root / 'procedures/receiver.md').read_text()
        self.assertIn('../../../../tier-0/ansible/roles/syslog_ng/tasks/storage.yml', storage)
        archive = (root / 'step-7a-nas-archive.md').read_text()
        for recipe in ('logging-archive.yml', 'logging-backup.yml'):
            self.assertIn('ansible/playbooks/deployment/' + recipe, archive)
            self.assertTrue((UPSTREAM / 'tier-0/ansible/playbooks/deployment' / recipe).is_file())
        workflow = yaml.safe_load((UPSTREAM / 'tier-0/ansible/playbooks/deployment/logging-workflow.yml').read_text())
        roles = [task['ansible.builtin.include_role'] for play in workflow for task in play.get('tasks', [])
                 if 'ansible.builtin.include_role' in task]
        for role in ({'name': 'syslog_ng', 'tasks_from': 'storage'},
                     {'name': 'logging_workflow', 'tasks_from': 'verify'}):
            self.assertIn(role, roles)
        redundant = root / "step-6b-redundant-intake.md"
        source = redundant.read_text(encoding="utf-8")
        for path in (
            "../../../tier-0/terraform/deployments/syslog/terraform.tfvars.example",
            "../../../tier-0/ansible/inventory/hosts.yml.example",
            "../../../tier-0/ansible/group_vars/syslog.yml.example",
            recipes + "foundation-logging.yml",
            "../../../shared/ansible/roles/log_forwarder/templates/sender.conf.j2",
        ):
            self.assertIn(f"]({path})", source)
            self.assertTrue((redundant.parent / path).is_file(), path)


if __name__ == "__main__":
    unittest.main()
