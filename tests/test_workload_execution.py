"""Render the actual Lab starter and compare it with isolated Kubernetes API records."""
from copy import deepcopy
from datetime import datetime, timedelta, timezone
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from jinja2 import Environment, StrictUndefined
import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts/skyview"))
import check_workload_execution as gate


def owner(obj):
    return [{"kind": obj["kind"], "name": obj["metadata"]["name"],
             "uid": obj["metadata"]["uid"], "controller": True}]


def meta(name, uid, namespace="lab-demo"):
    return dict(name=name, uid=uid, namespace=namespace)


class ServingWorkload(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.review, self.manifest, self.observation = (Path(temp.name) / p for p in ("review", "render", "readback"))
        self.prepare()

    def prepare(self, count=None, port=None, host="demo.lab.test"):
        ansible = ROOT / "tier-2/ansible"
        role = ansible / "roles/lab_environment"
        variables = yaml.safe_load((role / "defaults/main.yml").read_text())
        variables.update(yaml.safe_load((ansible / "group_vars/lab_environment.yml.example").read_text()))
        image = "registry.example.invalid/workload@sha256:" + "a" * 64
        variables.update(lab_environment_image=image, lab_environment_ingress_class="internal", lab_environment_host=host,
                         lab_environment_ingress_namespace="ingress")
        if count is not None:
            variables["lab_environment_replicas"] = count
        if port is not None:
            variables["lab_environment_port"] = port
        env = Environment(undefined=StrictUndefined)
        env.filters["to_json"] = json.dumps
        template = env.from_string((role / "templates/environment.yml.j2").read_text())
        raw = template.render(variables).encode()
        self.manifest.write_bytes(raw)
        resources = {doc["kind"]: doc for doc in yaml.safe_load_all(raw)}
        d, service = resources["Deployment"], resources["Service"]
        n = d["spec"]["replicas"]
        d["metadata"].update(uid="deployment-1", generation=3)
        d["status"] = dict(observedGeneration=3, replicas=n, updatedReplicas=n, readyReplicas=n,
                           availableReplicas=n, conditions=[dict(type="Available", status="True")])
        service["metadata"]["uid"] = "service-1"
        service["spec"].update(clusterIP="192.0.2.110", clusterIPs=["192.0.2.110"])
        rs = dict(kind="ReplicaSet", metadata=meta("lab-app-r3", "rs-3"),
                  spec=dict(template=deepcopy(d["spec"]["template"])))
        rs["metadata"]["ownerReferences"] = owner(d)
        conditions = [dict(type="Ready", status="True")]
        node = dict(kind="Node", metadata=meta("worker", "node-uid", None), status=dict(conditions=conditions))
        pods, endpoints = [], []
        for i in range(n):
            ip = f"192.0.2.{i+1}"
            pod = deepcopy(rs["spec"]["template"])
            pod["kind"] = "Pod"
            pod["metadata"].update(meta(f"lab-app-{i}", f"p{i}"), ownerReferences=owner(rs))
            pod["spec"]["nodeName"] = "worker"
            pod["status"] = dict(phase="Running", conditions=conditions, podIPs=[dict(ip=ip)],
                                 containerStatuses=[dict(name="app", ready=True, state=dict(running={}), imageID=image)])
            pods.append(pod)
            endpoints.append(dict(targetRef=dict(kind="Pod", **meta(f"lab-app-{i}", f"p{i}")),
                                  addresses=[ip], conditions=dict(ready=True)))
        routes = dict(kind="EndpointSlice", metadata=meta("lab-app-1", "slice-1"), endpoints=endpoints,
                      addressType="IPv4", ports=[dict(name="http", protocol="TCP", port=int(variables["lab_environment_port"]))])
        routes["metadata"].update(ownerReferences=owner(service), labels={"kubernetes.io/service-name": "lab-app"})
        now = datetime.now(timezone.utc)
        common = dict(cluster="lab", writer="tier2-operator", revision="r3")
        self.plan = dict(**common, attempt="test", namespace="lab-demo", deployment="lab-app",
                         service="lab-app", container="app", approved=True, nodeUIDs={"worker": "node-uid"},
                         manifestSHA256=sha256(raw).hexdigest(), maxAgeSeconds=120,
                         approvedAt=(now - timedelta(minutes=5)).isoformat())
        self.data = dict(**common, deployment=d, finalDeployment=deepcopy(d), replicaSet=rs, pods=pods,
                         service=service, endpointSlices=[routes], nodes=[node], authorityVerified=True,
                         stillCurrent=True, observedAt=now.isoformat())

    def check(self, data=None):
        self.review.write_bytes(json.dumps(self.plan).encode())
        observed = dict(data or self.data, reviewSHA256=sha256(self.review.read_bytes()).hexdigest())
        self.observation.write_bytes(json.dumps(observed).encode())
        return gate.evaluate(self.review, self.manifest, self.observation)

    def test_selected_and_scaled_populations(self):
        self.assertEqual(self.check()["readyPods"], 2)
        for count in (1, 5):
            self.prepare(count)
            result = self.check()
            self.assertEqual(result["readyPods"], count)
            self.assertEqual(result["servingNodes"], 1)
            self.assertEqual(result["serviceAcceptance"], "unassessed")

    def test_lab_reader_workload_and_ingress_have_separate_authority(self):
        rendered = {doc["kind"]: doc for doc in yaml.safe_load_all(self.manifest.read_bytes())}
        role, binding = rendered["Role"], rendered["RoleBinding"]
        self.assertEqual(binding["roleRef"]["name"], role["metadata"]["name"])
        self.assertEqual(binding["subjects"][0]["kind"], "Group")
        for rule in role["rules"]:
            self.assertTrue(set(rule["verbs"]) <= {"get", "list", "watch"})
            self.assertTrue(set(rule["resources"]).isdisjoint({"secrets", "*"}))
        account = rendered["ServiceAccount"]
        self.assertIs(account["automountServiceAccountToken"], False)
        pod = rendered["Deployment"]["spec"]["template"]["spec"]
        self.assertEqual(pod["serviceAccountName"], account["metadata"]["name"])
        self.assertTrue(rendered["Ingress"]["spec"]["tls"][0]["secretName"])
        self.assertFalse(any("secret" in volume for volume in pod["volumes"]))
        self.assertNotIn("Secret", rendered)

    def select_private_route(self, host="demo.lab.test"):
        resources = list(yaml.safe_load_all(self.manifest.read_bytes()))
        self.plan["privateRoute"] = dict(ingress="lab-app", host=host,
                                         tlsSecret="lab-tls", ingressClass="internal", ingressNamespace="ingress")
        self.data["ingress"] = next(row for row in resources if row["kind"] == "Ingress")
        self.data["networkPolicies"] = [row for row in resources if row["kind"] == "NetworkPolicy"]
        for i, row in enumerate([self.data["ingress"], *self.data["networkPolicies"]]):
            row["metadata"]["uid"] = f"object-{i}"

    def test_private_route_binds_namespace_policy_and_resolved_target_port(self):
        self.assertEqual(self.check()["routeConfiguration"], "unassessed")
        for count, port in ((2, 8080), (5, 9090)):
            self.prepare(count, port)
            self.select_private_route()
            self.assertEqual(self.check()["routeConfiguration"], "matched")
        for count, port, host in ((1, 8080, "demo.lab.test"), (2, 443, "demo.lab.test"),
                                  (2, 8080, "demo.internal.example.com")):
            self.prepare(count, port, host)
            self.select_private_route(host)
            with self.subTest(count=count, port=port, host=host), self.assertRaisesRegex(gate.Rejected, "invalid-lab-selection"):
                self.check()

    def test_route_requires_a_lab_namespace_and_allocated_service(self):
        self.select_private_route()
        for settings in ({}, {"clusterIP": "None", "clusterIPs": ["None"]},
                         {"clusterIP": "192.0.2.3", "clusterIPs": ["192.0.2.4"]}):
            data = deepcopy(self.data)
            spec = data["service"]["spec"]
            del spec["clusterIP"], spec["clusterIPs"]
            spec.update(settings)
            with self.subTest(settings=settings), self.assertRaises(gate.Rejected):
                self.check(data)
        raw = self.manifest.read_bytes().replace(b"lab-demo", b"control")
        self.manifest.write_bytes(raw)
        self.plan.update(namespace="control", manifestSHA256=sha256(raw).hexdigest())
        self.data = json.loads(json.dumps(self.data).replace("lab-demo", "control"))
        with self.assertRaisesRegex(gate.Rejected, "invalid-lab-selection"):
            self.check()

    def test_telemetry_needs_the_reviewed_policy_pair(self):
        policy = ROOT / "tier-2/ansible/roles/workload_telemetry/templates/network-policy.yml.j2"
        env = Environment(undefined=StrictUndefined)
        env.filters["to_json"] = json.dumps
        rendered = env.from_string(policy.read_text()).render(
            workload_telemetry_namespace="lab-demo", workload_telemetry_gateway_ports=[4317],
            workload_telemetry_gateway_cidrs=["192.0.2.200/32"])
        raw = self.manifest.read_bytes() + b"\n---\n" + rendered.encode()
        self.manifest.write_bytes(raw)
        self.plan["manifestSHA256"] = sha256(raw).hexdigest()
        self.select_private_route()
        with self.assertRaisesRegex(gate.Rejected, "unexpected-rendered-policies"):
            self.check()
        self.plan["privateRoute"]["telemetryPolicies"] = True
        self.assertEqual(self.check()["routeConfiguration"], "matched")
        policies = self.data["networkPolicies"]
        policies[-1]["spec"]["egress"] = [{}]
        with self.assertRaisesRegex(gate.Rejected, "changed-network-policy"):
            self.check()
        policies.pop()
        with self.assertRaisesRegex(gate.Rejected, "unexpected-namespace-policies"):
            self.check()

    def test_private_route_rejects_changed_or_additional_access(self):
        self.select_private_route()
        for path, replacement in (
                (("ingress", "spec", "ingressClassName"), "public"),
                (("ingress", "spec", "tls", 0, "secretName"), "other"),
                (("ingress", "spec", "rules", 0, "host"), "other.example.invalid"),
                (("ingress", "spec", "rules", 0, "http", "paths", 0, "backend", "service", "name"), "other"),
                (("service", "spec", "externalIPs"), ["192.0.2.1"]),
                (("networkPolicies", 0, "spec", "egress"), [{}]),
                (("networkPolicies", 1, "spec", "ingress", 0, "from"), [{"namespaceSelector": {}}]),
                (("networkPolicies", 1, "spec", "ingress", 0, "ports", 0, "port"), 9999)):
            data = deepcopy(self.data)
            target = data
            for key in path[:-1]:
                target = target[key]
            target[path[-1]] = replacement
            with self.subTest(path=path), self.assertRaises(gate.Rejected):
                self.check(data)
        self.data["networkPolicies"].append(deepcopy(self.data["networkPolicies"][1]))
        with self.assertRaisesRegex(gate.Rejected, "unexpected-namespace-policies"):
            self.check()

    def test_scope_and_currentness(self):
        for key, value in (("writer", "tier1"), ("revision", "r4"), ("cluster", "services"),
                           ("stillCurrent", False), ("authorityVerified", False),
                           ("observedAt", (datetime.now(timezone.utc) - timedelta(minutes=3)).isoformat())):
            with self.subTest(key=key), self.assertRaises(gate.Rejected):
                self.check(dict(self.data, **{key: value}))

    def test_same_count_with_wrong_execution(self):
        for path, replacement in (
                (("deployment", "status", "observedGeneration"), 2),
                (("deployment", "metadata", "namespace"), "other"),
                (("replicaSet", "metadata", "ownerReferences", 0, "uid"), "other"),
                (("pods", 0, "metadata", "ownerReferences", 0, "uid"), "rs-2"),
                (("pods", 0, "spec", "serviceAccountName"), "default"),
                (("pods", 0, "spec", "automountServiceAccountToken"), True),
                (("pods", 0, "status", "containerStatuses", 0, "imageID"), "other"),
                (("pods", 0, "spec", "nodeName"), "foreign"),
                (("nodes", 0, "metadata", "uid"), "replaced"),
                (("service", "spec", "ports", 0, "targetPort"), "other"),
                (("service", "spec", "publishNotReadyAddresses"), True),
                (("pods", 0, "spec", "containers", 0, "ports", 0, "containerPort"), 1234),
                (("endpointSlices", 0, "ports", 0, "port"), 1234),
                (("endpointSlices", 0, "ports", 0, "protocol"), "UDP"),
                (("endpointSlices", 0, "addressType"), "IPv6"),
                (("endpointSlices", 0, "endpoints", 0, "conditions", "serving"), False),
                (("endpointSlices", 0, "endpoints", 0, "targetRef", "uid"), "old"),
                (("endpointSlices", 0, "endpoints", 0, "addresses"), ["192.0.2.240"]),
                (("endpointSlices", 0, "metadata", "ownerReferences", 0, "uid"), "replaced"),
                (("endpointSlices", 0, "endpoints", 0, "conditions", "ready"), False),
                (("finalDeployment", "metadata", "uid"), "replaced")):
            data = deepcopy(self.data)
            target = data
            for key in path[:-1]:
                target = target[key]
            target[path[-1]] = replacement
            with self.subTest(path=path), self.assertRaises(gate.Rejected):
                self.check(data)

    def test_multiple_address_families_require_unambiguous_pod_addresses(self):
        extra = deepcopy(self.data["endpointSlices"][0])
        extra["metadata"].update(name="lab-app-v6", uid="slice-2")
        extra["addressType"] = "IPv6"
        self.data["endpointSlices"].append(extra)
        for i, (pod, target) in enumerate(zip(self.data["pods"], extra["endpoints"])):
            address = f"2001:db8::{i + 1}"
            pod["status"]["podIPs"].append(dict(ip=address))
            target["addresses"] = [address]
        self.assertEqual(self.check()["readyPods"], 2)
        self.data["pods"][1]["status"]["podIPs"][1]["ip"] = "2001:db8::1"
        extra["endpoints"][1]["addresses"] = ["2001:db8::1"]
        with self.assertRaisesRegex(gate.Rejected, "ambiguous-backend-address"):
            self.check()

    def test_missing_and_duplicate_backends(self):
        endpoints = self.data["endpointSlices"][0]["endpoints"]
        endpoints.pop()
        with self.assertRaisesRegex(gate.Rejected, "incomplete-backend-set"):
            self.check()
        endpoints.append(deepcopy(endpoints[0]))
        with self.assertRaisesRegex(gate.Rejected, "incomplete-backend-set"):
            self.check()

    def test_cli_withholds_replaced_render_without_reporting_raw_inputs(self):
        self.check()
        self.manifest.write_bytes(self.manifest.read_bytes() + b"# different\n")
        cmd = [sys.executable, gate.__file__, "--review", self.review, "--manifest", self.manifest,
               "--observation", self.observation]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        self.assertEqual(proc.returncode, 1)
        self.assertEqual(json.loads(proc.stdout), dict(status="withheld", reason="unbound-or-unapproved-release"))
        self.assertNotIn(str(self.manifest), proc.stdout)


if __name__ == "__main__":
    unittest.main()
