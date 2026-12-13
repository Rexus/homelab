"""Infrastructure diagnostics stay visible without moving Tier 0 control into Tier 1."""

import ipaddress
import re

import hcl2
import yaml

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


class InfrastructureMonitoring(TierRepositoryTestCase):
    def test_source_and_generated_guides_cover_netdata_and_hardware(self):
        self.generate()
        for docs in (UPSTREAM / "docs", self.root / "verify-architecture/docs/auto-docs"):
            stage = docs / "03-deployment/stage-08-observability"
            overview = (stage / "README.md").read_text()
            self.assertIn("## Step 13: Extend infrastructure collection", overview)
            self.assertIn('id="step-3-publish-and-verify-read-only-views"', overview)
            self.assertIn("(step-13-infrastructure-monitoring.md)", overview)
            for name in ("Netdata", "Proxmox", "hardware sensors", "observability_netdata_host_access_approved"):
                self.assertIn(name, overview)
            self.assertIn("critical alerting remain in Tier 0", " ".join(overview.split()))
            guide = " ".join((stage / "step-13-infrastructure-monitoring.md").read_text().split())
            for expected in ("owns infrastructure collection and credentials", "read-only", "Redfish", "IPMI",
                             "No monitor VM, search cluster or diagnostic parent is created again",
                             "approved metrics", "cannot mutate/power-cycle", "absent/stale sources are unknown",
                             "Parent loss triggers supported reconnect/failover", "history catch-up is measured",
                             "Tier 0 critical alerts still arrive while Tier 1"):
                self.assertIn(expected.lower(), guide.lower())
            for step in range(1, 6):
                self.assertIn(f"## {step}.", guide)
            design = (docs / "08-reference/capabilities/11-operations/03-observability.md").read_text()
            for expected in ("## Infrastructure coverage", "Netdata remains part of Observability",
                             "No Tier 1 access", "raw Tier 0 Netdata views or Functions",
                             "unknown, not evidence of health", "two diagnostic domains",
                             "no default native Netdata stream or parent replication"):
                self.assertIn(expected, design)

    def test_diagram_scope_matches_native_installers_and_tier_local_inventory(self):
        self.generate()
        for collection, prefix, docs in (
            (UPSTREAM, "", UPSTREAM / "docs"),
            (self.root, "verify-", self.root / "verify-architecture/docs/auto-docs"),
        ):
            starter = collection / f"{prefix}tier-1/clusters/tier1/platform/observability/kustomization.yaml"
            self.assertEqual(yaml.safe_load(starter.read_text())["resources"], [])
            inventory = collection / f"{prefix}tier-0/ansible/inventory/hosts.yml.example"
            groups = yaml.safe_load(inventory.read_text())["all"]["children"]
            self.assertIn("hypervisors", groups)
            tier0 = collection / f"{prefix}tier-0"
            networks = hcl2.loads((tier0 / "terraform/common.tfvars.example").read_text())["network_zones"]
            monitor = yaml.safe_load((tier0 / "ansible/group_vars/infrastructure_monitoring.yml.example").read_text())
            self.assertIn(ipaddress.ip_address(monitor["infrastructure_monitoring_listen_address"]),
                          ipaddress.ip_network(networks["management"]["cidr_ipv4"].strip('"')))
            self.assertEqual(monitor["infrastructure_monitoring_export_endpoint"], "")
            self.assertFalse((collection / f"{prefix}shared/ansible/inventory").exists())
            overview = (docs / "03-deployment/stage-08-observability/README.md").read_text()
            section = overview.split('<a id="figure-infrastructure-metrics"></a>', 1)[1]
            code = re.search(r"```mermaid\n(.*?)```", section, re.DOTALL)[1]
            for expected in ('subgraph T1["Tier 1"]', 'subgraph T0["Tier 0"]', "Tier 1 Kubernetes",
                             "Installed metric pipeline", "Existing independent Netdata",
                             "Native streaming", "VictoriaMetrics / both copies"):
                self.assertIn(expected, code)
            self.assertIn("roles/infrastructure_monitoring", overview)
            self.assertIn("roles/observability_platform", overview)
            for tier, role in (("tier-0", "infrastructure_monitoring"),
                               ("tier-1", "observability_platform")):
                self.assertTrue((collection / f"{prefix}{tier}/ansible/roles/{role}/tasks/main.yml").is_file())
            self.assertIn("flowchart BT", code)
            self.assertIn("Hosts -->|Host / storage health metrics| Parent", code)
            self.assertIn("BMC -->|Hardware health metrics| Parent", code)
            self.assertIn("Parent -->|Prometheus metrics| Export", code)
            self.assertIn("Export ---->|Approved OTLP metrics| Gateways", code)
