"""Architecture abstractions and deployment pictures retain their source contracts."""

import json
import re
import unittest
import xml.etree.ElementTree as ET
from urllib.parse import urlsplit

import hcl2
import yaml

from tier_repo_test_support import UPSTREAM
from test_tier_diagrams import FIGURES, IDENTITY_SVG, LOGGING_SVG, SIGNAL_SVG, figure_sources


DOCS = UPSTREAM / "docs"
FENCES = re.compile(r"```mermaid\n(.*?)```", re.DOTALL)
LINKS = re.compile(r"\[[^\]]+\]\(([^)]+)\)")


def inventory_groups(tier):
    path = UPSTREAM / tier / "ansible/inventory/hosts.yml.example"
    return yaml.safe_load(path.read_text())["all"]["children"]


def starter_proxmox_nodes(tier):
    """Resolve the selected control-plane placements, independent of worker counts."""
    path = UPSTREAM / tier / "terraform/deployments/kubernetes/terraform.tfvars.example"
    nodes = hcl2.loads(path.read_text(encoding="utf-8"), serialization_options=hcl2.SerializationOptions(
        strip_string_quotes=True, with_comments=False))["nodes"]
    members = inventory_groups(tier)["talos_control_plane"]["hosts"]
    return tuple(nodes[key]["node_name"] for key in sorted(members))


def guest_names(groups):
    return {name for group in groups.values() for name in (group.get("hosts") or {})}


def after_figure(text, figure):
    """Skip the outer link when an image also opens its full-size asset."""
    remainder = text[figure.end():]
    if figure[2] and text[figure.start() - 1:figure.start()] == "[":
        remainder = re.sub(r"^\]\([^)]+\)", "", remainder, count=1)
    return remainder.lstrip()


def mermaid_after_anchor(content, anchor):
    start = content.index(f'<a id="{anchor}"></a>')
    return FENCES.search(content, start)[1]


def visible_label(element):
    return " ".join(text.text or "" for text in element.iter("{http://www.w3.org/2000/svg}text"))


class DeploymentViews(unittest.TestCase):
    def test_stage_one_and_operations_share_the_focused_proxy_pair_view(self):
        relative_svg = "../../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg"
        for relative in (
            "deployment/stage-01-software-intake/README.md",
            "operations/02-software-intake/README.md",
        ):
            with self.subTest(page=relative):
                page = (DOCS / relative).read_text(encoding="utf-8")
                figures = list(FIGURES.finditer(page))
                published = [figure for figure in figures if figure[2] == relative_svg]
                self.assertNotIn("SoftwareIntakeSolutionDesign.svg", page)
                self.assertEqual(len(published), 1)
                figure = published[0]
                self.assertEqual(figure, figures[0])
                self.assertEqual(page[figure.start() - 1:figure.start()], "[")
                self.assertTrue(page[figure.end():].startswith(f"]({relative_svg})"))

    def test_platform_solution_provisions_and_verifies_independent_vm_groups(self):
        svg = ET.parse(UPSTREAM / "architecture/generated/platform/SharedPlatformSolution.svg")
        for path in ("platform/SharedPlatformSolution.svg", "platform/hosting/PlatformBaselineLifecycle.svg"):
            diagram = ET.parse(UPSTREAM / "architecture/generated" / path)
            self.assertNotRegex(visible_label(diagram), r"(?i)\bcache\b|\bintake\b")
            self.assertFalse(any("CACHE" in element.get("data-model", "") for element in diagram.iter()))
        edges = {e.get("data-relation"): (e.get("data-from"), e.get("data-to"))
                 for e in svg.iter() if e.get("data-relation")}
        platform = "occurrence:HL-SYSTEM#Shared%20platform"
        proxmox = "HL-MAINT-RUNTIMES"
        for request, action, assignment in (
            ("HL-FN-GUEST-PLAN", "HL-FN-PLATFORM-GUEST", "HL-ALLOC-PLATFORM-GUEST"),
            ("HL-FN-PROTECTION-PLAN", "HL-FN-PLATFORM-PROTECT-VMS", "HL-ALLOC-PROTECT-VMS"),
        ):
            self.assertEqual(edges[request], (action, "HL-FN-CAPACITY"))
            self.assertEqual(edges[assignment], (action, platform))
        self.assertEqual(edges["HL-VC-PROTECTION-PATH"],
                         ("HL-VC-PLATFORM-VM-PROTECTION", "HL-FN-PLATFORM-PROTECT-VMS"))
        self.assertEqual(edges["HL-ALLOC-HOSTING-PRODUCT"], (platform + "/Hosting", proxmox))
        self.assertEqual(edges["HL-ALLOC-STORAGE-PRODUCT"], (platform + "/Guest%20storage/local",
                         f"occurrence:{proxmox}#Local%20guest%20disks"))
        self.assertEqual(edges["HL-ALLOC-REPLICATED-STORAGE"], (platform + "/Guest%20storage/replicated",
                         "HL-PROXMOX-SHARED-STORE"))
        self.assertEqual(edges["HL-VM-DISK-RBD"], ("HL-PROXMOX-SHARED-STORE", "HL-MAINT-STORAGE"))
        self.assertIn("Proxmox ID · vm-data", visible_label(svg))
        self.assertIn("Ceph RBD · verify site pool", visible_label(svg))
        self.assertEqual(edges["HL-ALLOC-NETWORK-PRODUCT"], (platform + "/Guest%20network",
                         f"occurrence:{proxmox}#Guest%20attachment"))
        self.assertEqual(edges["HL-FN-HOST-MAINTENANCE-RULE"],
                         ("HL-FN-HOST-MAINTENANCE", "HL-REQ-HOST-MAINTENANCE"))
        self.assertEqual(edges["HL-ALLOC-HOST-MAINTENANCE"], ("HL-FN-HOST-MAINTENANCE", proxmox))

        selected = starter_proxmox_nodes("tier-0")
        self.assertEqual(len(selected), 3)
        self.assertEqual(len(set(selected)), 3)
        for tier in ("tier-1", "tier-2"):
            self.assertEqual(starter_proxmox_nodes(tier), selected, tier)
        runtimes = {e.get("data-model"): visible_label(e) for e in svg.iter()
                    if e.get("data-parent") == proxmox and "ProxmoxHostRuntime" in visible_label(e)}
        # The IaC starter assigns three voter VMs. The selected host pool also includes pve04.
        self.assertEqual(set(runtimes), {f"HL-MAINT-RUNTIME-{i:02}" for i in range(1, 5)})
        for i, name in enumerate([*selected, "pve04"], 1):
            runtime = f"HL-MAINT-RUNTIME-{i:02}"
            self.assertIn(name, runtimes[runtime])
            self.assertEqual(edges[f"HL-MAINT-PLACE-{i:02}"], (runtime, f"HL-MAINT-SERVER-{i:02}"))

    def test_ceph_roles_are_nested_under_the_real_host_occurrence(self):
        svg = ET.parse(UPSTREAM / "architecture/generated/platform/hosting/CephHostDeployment.svg")
        nodes = {e.get("data-model"): e for e in svg.iter() if e.get("data-model")}
        for i, letter in enumerate("ABCD", 1):
            runtime = "VIEW-CEPH-" + letter
            self.assertIn(f"pve{i:02}", visible_label(nodes[runtime]))
            self.assertIn("ProxmoxHostRuntime", visible_label(nodes[runtime]))
            services = f"occurrence:{runtime}#ceph"
            self.assertEqual(nodes[services].get("data-parent"), runtime)
            for role, expected in (("monitors", "1 MON"), ("objectStorageDaemons", "2 OSDs"),
                                   ("dataTier", "CephHostDataTier")):
                child = nodes[f"{services}/{role}"]
                self.assertEqual(child.get("data-parent"), services)
                self.assertIn(expected, visible_label(child))
            enabled = i <= 2
            self.assertIn("managerEnabled = " + str(enabled).lower(), visible_label(nodes[services]))
            self.assertEqual(services + "/managers" in nodes, enabled)
            if enabled:
                self.assertEqual(nodes[services + "/managers"].get("data-parent"), services)

    def test_host_maintenance_uses_the_same_runtime_type_on_four_distinct_servers(self):
        svg = ET.parse(UPSTREAM / "architecture/generated/platform/hosting/HostMaintenanceWindow.svg")
        nodes = {e.get("data-model"): e for e in svg.iter() if e.get("data-model")}
        allocations = {e.get("data-from"): e.get("data-to") for e in svg.iter()
                       if e.get("data-kind") == "allocation"}
        self.assertEqual(len(allocations), 4)
        for index in range(1, 5):
            runtime = f"HL-MAINT-RUNTIME-{index:02}"
            server = f"HL-MAINT-SERVER-{index:02}"
            self.assertEqual(allocations[runtime], server)
            self.assertEqual(nodes[runtime].get("data-parent"), "HL-MAINT-RUNTIMES")
            self.assertEqual(nodes[server].get("data-parent"), "HL-MAINT-SERVERS")
            self.assertIn(f"pve{index:02}", visible_label(nodes[runtime]))
            self.assertIn("ProxmoxHostRuntime", visible_label(nodes[runtime]))
        for kind in ("UC", "REQ", "FN", "VC"):
            self.assertIn(f"HL-{kind}-HOST-MAINTENANCE", nodes)
        self.assertIn("4 → 3 → 2 → 3 → 4", visible_label(nodes["HL-MAINT-CONFIG"]))
        self.assertIn("Recover the failed host first", visible_label(nodes["HL-FN-HOST-MAINTENANCE"]))
        self.assertNotRegex(visible_label(svg), r"(?i)\bcache\b|\bintake\b")

    def test_guest_vnets_and_host_fabric_have_separate_roles(self):
        platform = UPSTREAM / "architecture/generated/platform"
        solution = ET.parse(platform / "SharedPlatformSolution.svg")
        role = next(e for e in solution.iter()
                    if e.get("data-model") == "occurrence:HL-MAINT-RUNTIMES#Guest%20attachment")
        self.assertIn("Prepared SDN VNet", visible_label(role))
        variants = visible_label(ET.parse(platform / "ProxmoxGuestAttachmentVariants.svg"))
        self.assertIn("IaC override only", variants)
        self.assertIn("Proxmox SDN on vmbr0", variants)
        plan = ET.parse(platform / "networking/PlatformReferenceNetworkPlan.svg")
        segments = {e.get("data-model"): e for e in plan.iter() if e.get("data-model")}
        for segment, zone, label in (("VM-ADMINISTRATION", "CONTROL", "admin · VLAN 14"),
                                     ("HOST-MANAGEMENT", "FABRIC", "Host only · VLAN 10")):
            node = segments["HL-NET-" + segment]
            self.assertEqual(node.get("data-parent"), "HL-NET-ZONE-" + zone)
            self.assertIn(label, visible_label(node))
        underlay = ET.parse(platform / "networking/ProxmoxSwitchedHostNetworking.svg")
        nodes = {e.get("data-model"): e for e in underlay.iter() if e.get("data-model")}
        edges = {e.get("data-relation"): (e.get("data-from"), e.get("data-to"))
                 for e in underlay.iter() if e.get("data-relation")}

        def link(edge, start, end):
            self.assertEqual(edges["HL-UNDERLAY-" + edge], ("HL-UNDERLAY-" + start, "HL-UNDERLAY-" + end))

        def inside(child, owner, text):
            node = nodes["HL-UNDERLAY-" + child]
            self.assertEqual(node.get("data-parent"), "HL-UNDERLAY-" + owner)
            self.assertIn(text, visible_label(node))

        for i, path in enumerate(("FABRIC", "STORAGE")):
            bond, bridge = f"BOND{i}", f"BRIDGE{i}"
            inside(path + "-NICS", bond, "BondMember[memberCount]")
            inside(bond + "-SETTINGS", bond, "BondSettings")
            inside(bridge + "-SETTINGS", bridge, "BridgeSettings")
            link(path + "-CABLE", path + "-PORT-CHOICE", path + "-NICS")
            link(bond + "-BRIDGE", bond, bridge)
        link("GUEST-BRIDGE", "GUEST-TRUNK", "BRIDGE0")
        link("GUEST-SERVICES", "GUEST-TRUNK", "GATEWAY")
        link("HOST-GATEWAY", "MGMT-VLAN", "GATEWAY")
        manifest = json.loads((platform.parent / "manifest.json").read_bytes())
        vlans = manifest["configurationAssessment"]["switchedHostVlans"]
        guide = (DOCS / "deployment/foundation/proxmox/network.md").read_text(encoding="utf-8")
        for role, parent, edge, target in (
            ("MGMT-VLAN", "BRIDGE0", "MGMT", "HOST-MANAGEMENT"),
            ("QUORUM-VLAN", "BRIDGE0", "COROSYNC1", "COROSYNC-PRIMARY"),
            ("COROSYNC-SECONDARY", "BRIDGE1", "COROSYNC2", "STANDBY-NETWORK"),
            ("CEPH-PUBLIC-VLAN", "BRIDGE1", "CEPH-PUBLIC", "CEPH-PUBLIC"),
            ("CEPH-CLUSTER-VLAN", "BRIDGE1", "CEPH-CLUSTER", "CEPH-CLUSTER"),
        ):
            device = vlans["HL-UNDERLAY-" + role]
            inside(role, parent, device["name"])
            link(edge + "-BRIDGE", role, target)
            self.assertIn(f"VLAN {device['tag'][0]}", visible_label(nodes["HL-UNDERLAY-" + target]))
            self.assertIn(f"`{device['name']}`", guide)
            if edge.startswith("COROSYNC"):
                inside(role, parent, "HostVlan[1]")
                inside(role, parent, "standard MTU")
                segment = segments[device["network"]]
                self.assertEqual(segment.get("data-parent"), "HL-NET-ZONE-FABRIC")
                self.assertIn(f"Corosync {edge[-1]} · VLAN {device['tag'][0]}", visible_label(segment))
                self.assertIn("via " + device["bond"].split("-")[-1].lower(),
                              visible_label(nodes["HL-UNDERLAY-" + target]))

    def test_platform_examples_share_behavior_but_keep_tier_requests_and_guest_results_separate(self):
        svg = ET.parse(UPSTREAM / "architecture/generated/platform/PlatformGuestExamples.svg")
        nodes = {e.get("data-model"): e for e in svg.iter() if e.get("data-model")}
        edges = {e.get("data-relation"): (e.get("data-from"), e.get("data-to"))
                 for e in svg.iter() if e.get("data-relation")}
        selected = (
            ("CACHE", 1, "HL-PRODUCT-CACHE-1", "cache-1"),
            ("CACHE", 2, "HL-PRODUCT-CACHE-2", "cache-2"),
            ("INTAKE", 1, "HL-VERIFIED-PUBLICATION-GUEST", "intake-1"),
        )
        for owner, index, guest, key in selected:
            action = f"HL-{owner}-CREATE-{index}"
            self.assertIn(key, "".join(nodes[guest].itertext()))
            self.assertIn("TemplateGuestProvisioning", "".join(nodes[action].itertext()))
            self.assertEqual(edges[f"HL-{owner}-PROVENANCE-{index}"], (guest, action))
            self.assertEqual(edges[f"HL-{owner}-AUTHORITY-{index}"], (action, f"HL-{owner}-CAPACITY-CHANGE"))
        self.assertEqual({source for source, target in edges.values() if target == "HL-CACHE-HA-RULE"},
                         {"HL-PRODUCT-CACHE-1", "HL-PRODUCT-CACHE-2"})

    def test_platform_handoff_shows_both_evidence_sources_and_distinct_refusals(self):
        svg = ET.parse(UPSTREAM / "architecture/generated/platform/PlatformGuestProvisioning.svg")
        dependencies = {(e.get("data-from"), e.get("data-to"))
                        for e in svg.iter() if e.get("data-kind") == "dependency"}
        for client, supplier in (("WITHHOLD-CREATION", "CHECK-SELECTION"), ("COPY-BOOT-DISK", "CHECK-SELECTION"),
                                 ("INSPECT", "OBSERVE-PROVIDER"), ("INSPECT", "OBSERVE-GUEST"),
                                 ("HOLD", "INSPECT"), ("RELEASE", "INSPECT"), ("CONFIGURATION", "RELEASE")):
            self.assertIn((f"HL-GUEST-{client}", f"HL-GUEST-{supplier}"), dependencies)
        self.assertEqual({target for source, target in dependencies if source == "HL-GUEST-CONFIGURATION"},
                         {"HL-GUEST-RELEASE"})

    def test_capacity_views_preserve_refusal_degradation_and_both_deadlines(self):
        def relations(path):
            svg = ET.parse(UPSTREAM / "architecture/generated" / path)
            return {(e.get("data-from"), e.get("data-to"))
                    for e in svg.iter() if e.get("data-relation")}

        lifecycle = relations("platform/PlatformProtectedCapacity.svg")
        for client, supplier in (("REFUSE", "ELIGIBILITY"), ("MAINTAIN", "INITIAL"),
                                 ("WITHHOLD", "INITIAL"), ("LOSS", "MAINTAIN"), ("CLOCKS", "LOSS"),
                                 ("SURVIVORS", "LOSS"), ("ROUTE", "SURVIVORS"), ("SERVICE", "ROUTE"),
                                 ("REPAIR", "ROUTE"), ("ESCALATE", "ROUTE"), ("ESCALATE", "RECHECK"),
                                 ("RECHECK", "REPAIR"), ("RETURN", "RECHECK")):
            self.assertIn((f"HL-CAP-{client}", f"HL-CAP-{supplier}"), lifecycle)

        examples = relations("resilience/PlatformDegradation.svg")
        for scope, selection, case in (
            ("PUBLISHER", "HL-VERIFIED-PUBLICATION-GUEST", "HL-VC-PUBLISHER-RETURN"),
            ("CACHE", "HL-PRODUCT-CACHE-EXAMPLE", "HL-VC-CACHE-VM-LOSS"),
            ("HOSTS", "HL-PRODUCT-PROXMOX", "HL-VC-THREE-HOST-LOSS"),
        ):
            self.assertIn((case, f"HL-CAP-{scope}"), examples)
            self.assertIn((f"HL-CAP-{scope}", selection), examples)

        deadlines = relations("resilience/ServiceAndProtectionRestoration.svg")
        self.assertIn(("HL-RESTORATION-PLAN", "HL-RESTORATION-SLA"), deadlines)
        for milestone in ("SERVICE", "PROTECTION"):
            check = f"HL-SLA-{milestone}-CHECK"
            self.assertIn((check, "HL-RESTORATION-PLAN"), deadlines)
            self.assertIn((check, f"HL-SLA-{milestone}-EVIDENCE"), deadlines)
            self.assertIn(("HL-SLA-JOINT-CHECK", check), deadlines)

    def test_cache_placement_shows_one_rule_and_two_distinct_physical_paths(self):
        svg = ET.parse(UPSTREAM / "architecture/generated/software-intake/SoftwareIntakeCacheHostPlacement.svg")
        edges = {e.get("data-relation"): (e.get("data-from"), e.get("data-to"))
                 for e in svg.iter() if e.get("data-relation")}
        # These are initial design placements. The cache root leaves site assignments open.
        selected = starter_proxmox_nodes("tier-0")
        for i, slot in enumerate(("A", "B"), 1):
            member = f"HL-PRODUCT-CACHE-{i}"
            runtime = f"occurrence:HL-PRODUCT-PROXMOX#{selected[i - 1]}"
            equipment = f"occurrence:HL-SYSTEM#Hardware/Physical%20servers/host{slot}"
            self.assertEqual(edges[f"HL-CACHE-HA-{i}"], (member, "HL-CACHE-HA-RULE"))
            self.assertEqual(edges[f"HL-CACHE-INITIAL-{i}"], (member, runtime))
            self.assertEqual(edges[f"HL-PLACE-PROXMOX-{slot}"], (runtime, equipment))
        self.assertEqual(edges["HL-CACHE-HA-SUPERVISION"], ("HL-CACHE-HA-RULE", "HL-PROXMOX-HA-REFERENCE"))
        self.assertEqual(edges["HL-CACHE-HA-INTENT"], ("HL-CACHE-HA-RULE", "HL-REQ-PLATFORM-VM-PROTECTION"))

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

        def center_x(node):
            return node["x"] + node["width"] / 2

        vip_id = "HL-PRODUCT-CACHE-LISTENER"
        network = "HL-CACHE-EXTERNAL-EDGE"
        vip = layout[vip_id]
        clients = layout["HL-PRODUCT-CACHE-CLIENTS"]
        first, second = (layout[f"HL-PRODUCT-CACHE-{slot}"] for slot in (1, 2))
        frames = {row["id"]: row for row in view["boundaries"]}
        tier = frames["tier-2-cache"]
        lower = frames["lower-tier-clients"]
        self.assertEqual((tier["label"], lower["label"]), ("Tier 2", "Tier 1 / Tier 0"))
        self.assertLessEqual(tier["y"] + tier["height"], lower["y"])
        for node, frame in ((layout[network], tier), (first, tier), (second, tier), (clients, lower)):
            self.assertEqual(node["parent"], frame["id"])
            self.assertEqual(rendered[node["element"]].get("data-parent"), frame["id"])
            for axis, length in (("x", "width"), ("y", "height")):
                self.assertLessEqual(frame[axis], node[axis])
                self.assertLessEqual(node[axis] + node[length], frame[axis] + frame[length])
        upstream = layout["HL-PRODUCT-CACHE-SOURCES"]
        self.assertLessEqual(upstream["x"] + upstream["width"], tier["x"])
        self.assertIn("Cache VIP", visible_label(rendered[vip_id]))
        self.assertEqual(vip["parent"], network)
        self.assertEqual(rendered[vip_id].get("data-parent"), network)
        self.assertIn("External edge", visible_label(rendered[network]))
        request = relationships[("HL-PRODUCT-CACHE-CLIENTS", network)]
        self.assertIn("External edge.Cache VIP.inbound", visible_label(request))
        self.assertEqual(center_x(vip), center_x(clients))
        self.assertLessEqual(vip["y"] + vip["height"], clients["y"])
        self.assertEqual(center_x(first), center_x(second))
        self.assertLessEqual(first["y"] + first["height"], second["y"])

        for slot in (1, 2):
            with self.subTest(guest=f"cache-{slot}"):
                guest_id = f"HL-PRODUCT-CACHE-{slot}"
                os_id = f"occurrence:{guest_id}#Linux%20guest%20OS"
                squid_id = os_id + "/Squid"
                volume_id = f"occurrence:{guest_id}#scsi1"
                self.assertLessEqual(vip["x"] + vip["width"], layout[guest_id]["x"])
                self.assertIn(f"cache-{slot}", visible_label(rendered[guest_id]))
                self.assertIn("Squid", visible_label(rendered[squid_id]))
                self.assertIn("scsi1", visible_label(rendered[volume_id]))
                self.assertIn("/var/spool/squid", visible_label(rendered[volume_id]))
                self.assertIn("Linux guest OS", visible_label(rendered[os_id]))
                for child, parent in ((squid_id, os_id), (os_id, guest_id), (volume_id, guest_id)):
                    self.assertEqual(layout[child]["parent"], parent)
                    self.assertEqual(rendered[child].get("data-parent"), parent)

                for label, parent_id in (("keepalived", os_id), ("Cached content", volume_id)):
                    matching = [identity for identity, node in rendered.items()
                                if node.get("data-parent") == parent_id
                                and label.casefold() in visible_label(node).casefold()]
                    self.assertEqual(len(matching), 1, f"{label} visible under {parent_id}")
                    self.assertEqual(layout[matching[0]]["parent"], parent_id)

                # The pinned renderer anchors nested ports at the containing usage and
                # prints the complete port paths. Verify both ends of each distinct link.
                nic = f"occurrence:{guest_id}#VirtIO%20NIC"
                self.assertEqual(rendered[nic].get("data-parent"), guest_id)
                link = visible_label(relationships[(guest_id, network)])
                self.assertIn(f"cache-{slot}.VirtIO NIC.attachment", link)
                self.assertIn("External edge.guests", link)
                listener = visible_label(relationships[(network, guest_id)])
                self.assertIn("External edge.Cache VIP.dispatch", listener)
                self.assertIn(f"cache-{slot}.Linux guest OS.Squid.listener", listener)
                self.assertIn((guest_id, "HL-PRODUCT-CACHE-SOURCES"), relationships)

        # The connector belongs to the shared VM definition and has one native identity.
        detail = ET.parse(svg_file.with_name("SoftwareIntakeCacheGuestRealization.svg")).getroot()
        cache_io = [edge for edge in detail.iter() if edge.get("data-relation") == "HL-CACHE-IO"]
        self.assertEqual(len(cache_io), 1)
        self.assertEqual(cache_io[0].get("data-kind"), "connection")
        self.assertEqual(cache_io[0].get("data-from"), "HL-CACHE-OS")
        self.assertEqual(cache_io[0].get("data-to"), "HL-CACHE-DATA-DISK")
        self.assertIn("Cache I/O", visible_label(cache_io[0]))

        parts = {n.get("data-model"): n for n in detail.iter() if n.get("data-model")}
        self.assertEqual(parts["HL-CACHE-HOST-IP"].get("data-parent"), "HL-CACHE-OS")
        self.assertEqual(parts["HL-CACHE-SUBNET"].get("data-parent"), network)
        self.assertFalse(parts["HL-CACHE-VNET"].get("data-parent"))
        links = {e.get("data-relation"): e for e in detail.iter() if e.get("data-relation")}
        for key, start, end in (("SDN-LINK", "HL-CACHE-NIC", "HL-CACHE-VNET"),
                                ("VNET-REALIZATION", "HL-CACHE-VNET", network),
                                ("IP-SETTINGS", "HL-CACHE-HOST-IP", "HL-CACHE-SUBNET"),
                                ("OS-INTERFACE", "HL-CACHE-HOST-IP", "HL-CACHE-NIC")):
            link = links["HL-CACHE-" + key]
            self.assertEqual((link.get("data-from"), link.get("data-to")), (start, end))
        self.assertIn("Prepared VNet.External edge", visible_label(links["HL-CACHE-SDN-LINK"]))
        self.assertIn("edge · no guest VLAN tag", visible_label(parts["HL-CACHE-VNET"]))
        intake = ET.parse(svg_file.with_name("VerifiedPublicationGuestRealization.svg"))
        delivery = next(e for e in intake.iter() if e.get("data-relation") == "HL-VERIFIED-PUBLICATION-NIC-LINK")
        self.assertEqual(delivery.get("data-to"), "HL-VERIFIED-PUBLICATION-NETWORK")
        self.assertIn("build VNet", visible_label(delivery))

    def test_both_guests_are_full_clones_of_one_template(self):
        svg = ET.parse(UPSTREAM / "architecture/generated/software-intake/SoftwareIntakeCacheFullClones.svg")
        nodes = {node.get("data-model"): node.get("data-parent") for node in svg.iter() if node.get("data-model")}
        edges = {edge.get("data-relation"): edge for edge in svg.iter() if edge.get("data-relation")}
        source = "occurrence:HL-CACHE-TEMPLATE#"
        image = source + "Approved%20boot%20image"
        contents = image + "/Linux%20OS%20contents"
        self.assertEqual(nodes[source + "Template%20scsi0"], "HL-CACHE-TEMPLATE")
        self.assertEqual(nodes[image], "HL-CACHE-TEMPLATE")
        self.assertEqual(nodes[contents], image)
        self.assertEqual(nodes[contents + "/QEMU%20guest-agent%20package"], contents)
        for slot in (1, 2):
            guest = f"HL-PRODUCT-CACHE-{slot}"
            edge = edges[f"HL-CACHE-{slot}-CLONE-SOURCE"]
            self.assertEqual(edge.get("data-from"), guest)
            self.assertEqual(edge.get("data-to"), "HL-CACHE-TEMPLATE")
            self.assertIn("Full clone", "".join(edge.itertext()))
            for device in ("scsi0%20%C2%B7%20OS%20disk", "scsi1", "VirtIO%20NIC", "CloudInit%20drive",
                           "Fresh%20vTPM%202.0", "vTPM%20state"):
                self.assertEqual(nodes[f"occurrence:{guest}#{device}"], guest)

    def test_platform_template_supplies_both_managed_guest_profiles(self):
        generated = UPSTREAM / "architecture/generated"
        platform = ET.parse(generated / "platform/hosting/ManagedLinuxTemplate.svg")
        edges = {e.get("data-relation"): (e.get("data-from"), e.get("data-to"))
                 for e in platform.iter() if e.get("data-relation")}
        self.assertEqual(edges["HL-MANAGED-LINUX-IMPORT"],
                         ("HL-MANAGED-LINUX-SOURCE-DISK", "HL-MANAGED-LINUX-IMAGE"))
        self.assertEqual(edges["HL-TEMPLATE-IMPORT-STORE"],
                         ("HL-MANAGED-LINUX-IMAGE", "HL-TEMPLATE-IMAGE-STORE"))
        self.assertEqual(edges["HL-MANAGED-LINUX-INSTALL"],
                         ("HL-MANAGED-LINUX-AGENT", "HL-MANAGED-LINUX-PACKAGE"))
        self.assertEqual(edges["HL-MANAGED-LINUX-PROVISION"],
                         ("HL-MANAGED-LINUX-VM", "HL-PLATFORM-MANAGED-LINUX"))
        for filename, owner in (("SoftwareIntakeCacheGuestRealization.svg", "HL-CACHE-OS"),
                                ("VerifiedPublicationGuestRealization.svg", "HL-VERIFIED-PUBLICATION-LINUX")):
            with self.subTest(view=filename):
                guest = ET.parse(generated / "software-intake" / filename)
                agent = f"occurrence:{owner}#QEMU%20guest%20agent"
                rendered = [n for n in guest.iter() if n.get("data-model") == agent]
                self.assertEqual(len(rendered), 1)
                self.assertEqual(rendered[0].get("data-parent"), owner)
                self.assertIn("QEMU guest agent", visible_label(rendered[0]))

    def test_trust_guides_show_focused_views_and_keep_historical_details(self):
        cryptography = "reference/capabilities/08-cryptography"
        cases = (
            ("deployment/stage-02-trust/procedures/pkcs11-remoting.md",
             "HomelabHsmAccess.svg", "hsm-client-path", "pkcs11-provider-placement.svg"),
            (f"{cryptography}/04-usb-hsm.md",
             "HomelabUsbHsm.svg", "usb-hsm-internals", "usb-key-service-context.svg"),
            (f"{cryptography}/01-certificate-authority.md",
             "HomelabOfflineCertificateAuthority.svg", "offline-ca-ceremony", 'id="figure-root-signing-exchange"'),
            ("reference/capabilities/04-hosting/01-runtime.md",
             "HomelabRuntimeTrust.svg", "runtime-service-trust", "boot-integrity-key-protection.svg"),
        )
        for guide, svg_name, view_id, companion in cases:
            with self.subTest(guide=guide):
                document = DOCS / guide
                text = document.read_text(encoding="utf-8")
                targets = re.findall(r"\[!\[[^\]\n]+\]\(([^)]+)\)\]\(\1\)", text)
                owner = "service-access" if view_id == "runtime-service-trust" else "trust"
                expected = UPSTREAM / "architecture/generated" / owner / svg_name
                self.assertIn(expected.resolve(), [(document.parent / target).resolve() for target in targets])
                self.assertEqual(ET.parse(expected).getroot().get("data-view-id"), view_id)
                self.assertIn(companion, text)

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

    def test_trust_companion_mermaid_keeps_custody_outside_tier_zero(self):
        capability = "reference/capabilities/08-cryptography"
        figures = {
            f"{capability}/01-certificate-authority.md": "Root",
            f"{capability}/06-vault-seal.md": "Custody",
            f"{capability}/README.md": "Root",
            "deployment/stage-02-trust/step-1b-usb-hsm.md": "Custody",
            "deployment/stage-06-secrets/step-11b-openbao.md": "Custody",
            "deployment/stage-06-secrets/step-1b-vault-vm.md": "Recovery",
        }
        for relative, role in figures.items():
            with self.subTest(guide=relative):
                diagram = FENCES.search((DOCS / relative).read_text(encoding="utf-8")).group(1)
                groups = []
                declared = False
                for line in diagram.splitlines():
                    statement = line.strip()
                    group = re.match(r"subgraph\s+(\w+)\[", statement)
                    if group:
                        groups.append(group[1])
                    elif statement == "end":
                        groups.pop()
                    elif statement.startswith(role + "["):
                        self.assertNotIn("T0", groups)
                        declared = True
                self.assertTrue(declared)
                self.assertFalse(groups)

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
        self.assertEqual(figure_sources(DOCS / 'operations/06-resilience/protected-logging.md')[0],
                         LOGGING_SVG.read_text())
        health = next(code for code in FENCES.findall((DOCS / 'operations/06-resilience/protected-logging.md').read_text())
                      if 'participant Watchdog as External watchdog' in code)
        for interaction in ('Archive->>Watchdog: Checkpoint success ping',
                            'Backup->>NAS: Read and verify checkpoint with read-only access',
                            'Backup->>Watchdog: Backup success ping'):
            self.assertIn(interaction, health)

    def test_identity_networks_namespace_and_incoming_rule_have_distinct_scopes(self):
        cases = (
            ("reference/capabilities/09-identity/README.md", 0),
        )
        for relative, index in cases:
            code = FENCES.findall((DOCS / relative).read_text())[index]
            stack, scopes = [], {}
            for line in code.splitlines():
                group = re.match(r'\s*subgraph (\w+)\[', line)
                node = re.match(r'\s*(\w+)(?:\[|\{)', line)
                if group:
                    scopes[group[1]] = tuple(stack)
                    stack.append(group[1])
                elif line.strip() == 'end':
                    stack.pop()
                elif node:
                    scopes[node[1]] = tuple(stack)
            self.assertEqual(scopes['NetworkRule'], ())
            self.assertIn('T0', scopes['Ingress'])
            self.assertIn('Cluster', scopes['Ingress'])
            self.assertIn('Cluster', scopes['IdPNamespace'])
            self.assertIn('IdPNamespace', scopes['Data'])
            self.assertNotIn('Cluster', scopes['Directory'])
            self.assertIn('IdentityServices', scopes['Directory'])
            self.assertIn('class IdentityServices deploymentGroup', code)
            self.assertIn('class NetworkRule policy', code)
            self.assertIn('NetworkRule -. Governs HTTPS .-> Ingress', code)
            self.assertNotRegex(code, r'(?m)^\s*NetworkRule\s+(?:-->|<-->|--)')
            self.assertRegex(code, r'(?m)^  class Ingress(?:,Service)? traffic$')
            self.assertNotIn('Identity service networks', code)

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
        self.assertIn(IDENTITY_SVG.read_text(),
                      figure_sources(DOCS / 'deployment/stage-05-identity/README.md'))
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
        code = figure_sources(DOCS / "deployment/stage-06-secrets/README.md")[0]
        self.assertIn(f"netbox web x{web} / worker x{worker}", code)
        self.assertIn(f'vault x{defaults["control_applications_vault_replicas"]}', code)
        self.assertIn(f'netbox-db x{defaults["control_applications_database_instances"]}', code)
        node = ET.fromstring(code).find(".//{http://www.w3.org/2000/svg}g[@id='Added']")
        self.assertEqual(node.get('class'), 'group')

    @staticmethod
    def visible_guest_labels(figure):
        if figure.startswith('<svg'):
            return '\n'.join(''.join(label.itertext()) for label in
                             ET.fromstring(figure).iter('{http://www.w3.org/2000/svg}text'))
        return '\n'.join(re.findall(r'\["([^"\n]+)"\]', figure))

    def test_operating_reference_aggregates_keep_the_owned_guest_names(self):
        cases = (
            ("01-hosting/kubernetes-and-labs.md", 0, "tier-0", ("talos_control_plane", "cluster_endpoint")),
            ("02-software-intake/verified-publication.md", 0, "tier-1", ("software_intake",)),
            ("03-cryptography/README.md", 0, "tier-0", ("issuing_ca", "identity_primary", "identity_replicas")),
            ("05-delivery.md", 0, "tier-1", ("development_data",)),
            ("06-resilience/protected-logging.md", 0, "tier-0", ("foundation_logging",)),
            ("06-resilience/observability.md", "figure-observability-vm-operations", "tier-1", ("observability",)),
        )
        for relative, locator, tier, selected in cases:
            with self.subTest(page=relative):
                guide = DOCS / "operations" / relative
                if isinstance(locator, str):
                    code = mermaid_after_anchor(guide.read_text(encoding="utf-8"), locator)
                else:
                    code = figure_sources(guide)[locator]
                guest_labels = self.visible_guest_labels(code)
                groups = inventory_groups(tier)
                for name in guest_names({key: groups[key] for key in selected}):
                    matches = re.findall(rf"(?<![\w-]){re.escape(name)}(?![\w-])", guest_labels)
                    self.assertEqual(len(matches), 1, f"{relative}: one depicted guest or named aggregate: {name}")

    def test_identity_replica_views_match_the_product_defaults(self):
        defaults = yaml.safe_load((UPSTREAM /
            "tier-0/ansible/roles/control_applications/defaults/main.yml").read_text())
        guide = DOCS / 'deployment/stage-05-identity/README.md'
        self.assertIn('../../reference/diagrams/identity-operations.svg', guide.read_text())
        stage = ' '.join(ET.parse(IDENTITY_SVG).getroot().itertext())
        operation = ' '.join(ET.parse(IDENTITY_SVG).getroot().itertext())
        for code in (stage, operation):
            self.assertIn(f'PostgreSQL x{defaults["control_applications_database_instances"]}', code)
            self.assertIn("control_cluster", code)
            self.assertIn("Identity Network / identity", code)
        self.assertIn(f'IdP pods x{defaults["control_applications_keycloak_replicas"]}', operation)
        ingress = (UPSTREAM /
            "tier-0/ansible/roles/control_applications/templates/ingress.yml.j2").read_text()
        self.assertIn("keycloak-http", ingress)
        self.assertIn('keycloak-http', stage)

    def test_operations_capability_entries_open_with_the_deployed_view(self):
        entries = (
            "01-hosting/README.md", "01-hosting/kubernetes-and-labs.md",
            "02-software-intake/README.md", "02-software-intake/verified-publication.md",
            "03-cryptography/README.md", "03-cryptography/certificate-authority.md",
            "04-identity.md", "05-delivery.md", "06-resilience/README.md",
            "06-resilience/protected-logging.md", "06-resilience/observability.md",
            "06-resilience/backups/postgresql.md", "06-resilience/backups/gitlab-data.md",
            "06-resilience/recovery/platform.md",
        )
        for relative in entries:
            with self.subTest(page=relative):
                page = (DOCS / "operations" / relative).read_text()
                figure = FIGURES.search(page)
                self.assertIsNotNone(figure, "Show the selected deployment before task/configuration tables")
                first_table = re.search(r"(?m)^\|", page)
                if first_table:
                    self.assertLess(figure.start(), first_table.start())
                caption = after_figure(page, figure).splitlines()[0]
                self.assertRegex(caption, r"^(?:\*\*[^*]+:\*\* )?\*Figure(?: \d+ -|:) ")

    def test_architecture_diagrams_use_roles_not_site_guest_keys(self):
        names = set().union(*(guest_names(inventory_groups(f"tier-{tier}")) for tier in range(3)))
        documents = list((DOCS / "reference/capabilities").rglob("*.md"))
        self.assertTrue(documents, "Architecture correspondence check discovered no documents")
        for document in documents:
            for code in FENCES.findall(document.read_text()):
                for name in names:
                    self.assertNotRegex(code, rf"(?<![\w-]){re.escape(name)}(?![\w-])", str(document))

    def test_every_deployment_diagram_declares_scope_and_traceable_links(self):
        checked = 0
        for document in (DOCS / "deployment").rglob("*.md"):
            content = document.read_text()
            for fence in FIGURES.finditer(content):
                caption = after_figure(content, fence).split("\n\n", 1)[0]
                self.assertRegex(caption, r"^\*\*(?:IaC(?: / (?:Ceremony|Integration|Approval))?|Manual|Integration|Workflow|Design view):\*\*", str(document))
                paths = LINKS.findall(caption)
                self.assertTrue(paths, str(document))
                for path in paths:
                    if not path.startswith(("https://", "http://", "#")):
                        self.assertTrue((document.parent / path.split("#", 1)[0]).exists(), path)
                if caption.startswith(("**IaC:**", "**Integration:**")):
                    self.assertTrue(any(re.search(r"/(?:tier-[012]|shared)/", path) for path in paths),
                                    str(document))
                checked += 1
        self.assertGreaterEqual(checked, 30)

    def test_deployment_resource_views_account_for_the_selected_starter_hosts(self):
        # A compact provider view can precede the detailed resource figure. Locate the
        # member inventory by its stable guide anchor and check the native scope separately.
        def resource_figure(relative, locator):
            page = DOCS / "deployment" / relative
            if isinstance(locator, str):
                return mermaid_after_anchor(page.read_text(encoding="utf-8"), locator)
            return figure_sources(page)[locator]

        vault = "reference-expected-outcome-dedicated-vault-runtime"
        lab = "reference-expected-outcome-selected-workload-runtimes"
        # Each row expands an actual input/inventory selection, not a second guest catalogue.
        cases = [
            ("stage-03-logging/README.md", 1, "tier-0", "syslog", ["foundation_logging"]),
            ("stage-02-trust/README.md", 0, "tier-0", "foundation", ["issuing_ca"]),
            ("stage-02-trust/step-1b-usb-hsm.md", 0, "tier-0", "hsm", ["hsm_gateways"]),
            ("stage-05-identity/README.md", 1, "tier-0", "foundation",
             ["issuing_ca", "identity_primary", "identity_replicas"]),
            ("stage-04-kubernetes/README.md", 0, "tier-0", "kubernetes", ["talos_control_plane"]),
            ("stage-06-secrets/step-1b-vault-vm.md", vault, "tier-0", "vault", ["vault"]),
            ("stage-08-observability/step-1b-dedicated-vms.md", 0, "tier-1", "observability",
             ["observability"]),
            ("stage-07-delivery/README.md", 0, "tier-1", "kubernetes", ["talos_control_plane"]),
            ("stage-09-development/step-1b-source-control-vm.md", 0, "tier-1", "development",
             ["development_platform"]),
            ("stage-09-development/step-14b-podman-runner.md", 0, "tier-1", "podman-runner", ["podman_runner"]),
            ("stage-09-development/step-15b-image-based-linux.md", 0, "tier-0", "immutable-template",
             ["immutable_template_builders"]),
            ("stage-07-delivery/procedures/edge-proxy.md", 1, "tier-2", "edge", ["edge_load_balancers"]),
            ("stage-10-lab-environments/README.md", lab, "tier-2", "kubernetes", ["talos_control_plane"]),
            ("stage-10-lab-environments/README.md", lab, "tier-2", "lab", ["lab"]),
            ("stage-10-lab-environments/README.md", lab, "tier-0", "infrastructure-runner", ["infrastructure_runner"]),
        ]
        selections = {}
        for relative, index, tier, setup, selected in cases:
            with self.subTest(document=relative, setup=setup):
                code = resource_figure(relative, index)
                groups = inventory_groups(tier)
                hosts = guest_names({name: groups[name] for name in selected})
                selections.setdefault((relative, index), set()).update(hosts)
                inputs = (UPSTREAM / tier / f"terraform/deployments/{setup}/terraform.tfvars.example").read_text()
                self.assertTrue(hosts)
                labels = self.visible_guest_labels(code) if code.startswith('<svg') else code
                directory_guests = guest_names({key: groups[key] for key in selected if key.startswith("identity_")})
                for name in hosts:
                    # Stage 2 creates the issuer. Stage 5 selects the commented FreeIPA pair.
                    staged = r"#\s*" if relative.startswith("stage-05-identity/") and name in directory_guests else ""
                    self.assertRegex(inputs, rf'(?m)^\s*{staged}(?:"{re.escape(name)}"|{re.escape(name)})\s*=\s*\{{')
                    self.assertEqual(len(re.findall(rf"(?<![\w-]){re.escape(name)}(?![\w-])", labels)), 1,
                                     f"{relative}: one depicted instance per guest key: {name}")
                self.assertIn(f"Tier {tier[-1]}", code)
        all_hosts = set().union(*(guest_names({name: group for name, group in inventory_groups(f"tier-{tier}").items()
                                             if name != "hypervisors"}) for tier in range(3)))
        for (relative, index), selected in selections.items():
            code = resource_figure(relative, index)
            labels = self.visible_guest_labels(code) if code.startswith('<svg') else code
            drawn = {name for name in all_hosts if re.search(rf"(?<![\w-]){re.escape(name)}(?![\w-])", labels)}
            self.assertEqual(drawn, selected, relative)

    def test_vault_and_lab_design_views_keep_their_deployment_subjects(self):
        for guide, expected in (
            ("stage-06-secrets/step-1b-vault-vm.md", {"HL-VAULT-SERVER-VM-GUEST": "vault-1"}),
            ("stage-10-lab-environments/README.md", {"HL-LAB-VM-EXAMPLE": "lab-1", "HL-LAB-LXC-EXAMPLE": "util-1",
                                                   "HL-LAB-RUNTIME-KAAS": "Lab", "HL-LAB-RUNTIME-TIER0": "Tier 0"}),
        ):
            svg = ET.fromstring(figure_sources(DOCS / "deployment" / guide)[0])
            for identity, label in expected.items():
                with self.subTest(guide=guide, element=identity):
                    subject, = svg.findall(f".//*[@data-model='{identity}']")
                    self.assertIn(label, " ".join(subject.itertext()))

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
            stage_docs = "\n".join(path.read_text() for path in (DOCS / "deployment" / stage).rglob('*.md'))
            self.assertIn(f"ansible/playbooks/deployment/{recipe}.yml", stage_docs, stage)
            self.assertTrue((UPSTREAM / tier / f"ansible/playbooks/deployment/{recipe}.yml").is_file())
            starter = UPSTREAM / tier / f"clusters/tier{tier[-1]}" / relative
            config = yaml.safe_load((starter / "kustomization.yaml").read_text())
            self.assertFalse(config.get("resources"), starter)

    def test_cluster_logging_picture_matches_tier_owned_node_streams(self):
        inputs = yaml.safe_load((UPSTREAM / "tier-0/ansible/group_vars/cluster_security_logging.yml.example").read_text())
        document = (DOCS / "deployment/stage-04-kubernetes/README.md").read_text()
        picture = mermaid_after_anchor(document, "figure-3-protected-cluster-collection")
        nodes = inputs["cluster_security_logging_nodes"]
        self.assertEqual({node["name"] for node in nodes},
                         set(inventory_groups("tier-0")["talos_control_plane"]["hosts"]))
        for node in nodes:
            self.assertEqual(picture.count(f'security-log-{node["stream"]}'), 1)
        for expected in ("Existing log-1", "mTLS"):
            self.assertIn(expected, picture)
        self.assertIn('collectors do not replicate queue contents', document)

    def test_observability_pictures_account_for_selected_native_releases_and_counts(self):
        from test_tier_observability_platform import ROLE, platform_inputs, render_template
        inputs = platform_inputs()
        releases = yaml.safe_load(render_template(ROLE, 'releases.yml.j2', inputs))
        pictures = figure_sources(DOCS / 'deployment/stage-08-observability/README.md')
        for release in releases:
            self.assertIn(release['name'], pictures[0], release['name'])
        expected_counts = {
            'otel-gateway': 'observability_gateway_replicas',
            'data-prepper': 'observability_prepper_replicas',
            'opensearch': 'observability_search_replicas',
        }
        guide = DOCS / 'deployment/stage-08-observability/README.md'
        self.assertIn('../../reference/diagrams/signal-pipelines.svg', guide.read_text())
        self.assertIn('../../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg', guide.read_text())
        svg = ET.parse(SIGNAL_SVG).getroot()
        for name, key in expected_counts.items():
            match = next(node for node in svg.iter() if node.get('data-replicas') and name in ''.join(node.itertext()))
            self.assertEqual(int(match.get('data-replicas')), inputs[key])
        bridge = next(code for code in pictures if 'Allowlisted metric bridge' in code)
        self.assertIn('Tier 0', bridge)


if __name__ == "__main__":
    unittest.main()
