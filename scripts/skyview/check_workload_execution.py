"""Compare a reviewed Deployment and Service with private, read-only Kubernetes observations."""

import argparse
from datetime import datetime, timezone
from hashlib import sha256
from ipaddress import ip_address
import json
from pathlib import Path
import re
import sys

import yaml

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "shared/scripts"), str(ROOT / "tier-1/scripts")]
from check_control_database_counts import ManifestLoader
from check_restoration import parse_json
from promotion_flux import contains, target_healthy
from proxmox_capacity import Rejected, check_freshness, name, require, timestamp, valid_id


def one(rows, reason):
    matches = list(rows)
    require(len(matches) == 1, reason)
    return matches[0]


def identity(obj, kind, namespace, expected=None):
    meta = obj["metadata"]
    require(obj["kind"] == kind and meta.get("namespace") == namespace and name(meta["name"])
            and (expected is None or meta["name"] == expected) and not meta.get("deletionTimestamp")
            and name(meta["uid"]), "wrong-object-scope")
    return meta["uid"]


def owned_by(obj, owner):
    ref = one((r for r in obj["metadata"]["ownerReferences"] if r.get("controller") is True),
              "ambiguous-controller")
    require(ref["kind"] == owner["kind"] and ref["uid"] == owner["metadata"]["uid"]
            and ref["name"] == owner["metadata"]["name"], "wrong-controller")


def ready(obj):
    conditions = obj["status"]["conditions"]
    return one((r for r in conditions if r["type"] == "Ready"), "missing-or-ambiguous-readiness")["status"] == "True"


def deployment(desired, live):
    meta = desired["metadata"]
    uid = identity(live, "Deployment", meta["namespace"], meta["name"])
    # The Flux comparator accepts a reviewed subset of server-defaulted fields.
    expected = {**desired, "metadata": {"annotations": {}, **meta}}
    require(valid_id(live["metadata"]["generation"]) and valid_id(live["spec"].get("replicas", 1))
            and all(valid_id(live["status"][field]) for field in
                    ("observedGeneration", "replicas", "updatedReplicas", "readyReplicas", "availableReplicas"))
            and not live["spec"].get("paused", False) and target_healthy({"desired": expected}, live),
            "unconverged-deployment")
    return uid, live["metadata"]["generation"]


def backend_ports(service, container):
    """Resolve each reviewed Service port to its port on the application container."""
    ports = set()
    for port in service["ports"]:
        protocol = port.get("protocol", "TCP")
        target = port.get("targetPort", port["port"])
        key = "name" if isinstance(target, str) else "containerPort"
        match = one((p for p in container["ports"] if p.get(key) == target
                     and p.get("protocol", "TCP") == protocol), "unresolved-application-port")
        require(valid_id(match["containerPort"]) and match["containerPort"] <= 65535, "invalid-application-port")
        ports.add((port.get("name", ""), protocol, match["containerPort"]))
    require(ports and len(ports) == len(service["ports"]), "missing-or-ambiguous-service-ports")
    return ports


def targets(slices, service, namespace, pods, expected_ports):
    seen = set()
    addresses = {}
    for item in slices:
        identity(item, "EndpointSlice", namespace)
        owned_by(item, service)
        require(item["metadata"]["labels"]["kubernetes.io/service-name"] == service["metadata"]["name"],
                "different-service")
        ports = {(p.get("name", ""), p["protocol"], p["port"]) for p in item["ports"]}
        require(ports == expected_ports and len(ports) == len(item["ports"]), "wrong-backend-port")
        for endpoint in item["endpoints"]:
            ref, state = endpoint["targetRef"], endpoint["conditions"]
            require(state["ready"] is True and state.get("serving", True) is True
                    and state.get("terminating", False) is False
                    and ref["kind"] == "Pod" and ref["namespace"] == namespace
                    and ref["uid"] in pods and ref["name"] == pods[ref["uid"]]["metadata"]["name"],
                    "unexpected-backend")
            pod_ips = {entry["ip"] for entry in pods[ref["uid"]]["status"]["podIPs"]}
            require(endpoint["addresses"] and set(endpoint["addresses"]) <= pod_ips, "wrong-backend-address")
            for value in endpoint["addresses"]:
                address = ip_address(value)
                require(item["addressType"] == f"IPv{address.version}"
                        and addresses.setdefault(address, ref["uid"]) == ref["uid"], "ambiguous-backend-address")
            seen.add(ref["uid"])
    require(seen == pods.keys(), "incomplete-backend-set")


def private_route(route, observed, desired, service, ports, replicas, resources):
    """Compare the selected Lab route and approved policy set. No DNS, TLS or packet verdict."""
    namespace = service["metadata"]["namespace"]
    port_name, protocol, number = one(ports, "ambiguous-lab-port")
    require(all(name(route[k]) for k in ("host", "tlsSecret", "ingressClass", "ingressNamespace", "ingress"))
            and re.fullmatch(r"lab-[a-z0-9][a-z0-9-]{0,45}", namespace)
            and re.fullmatch(r"[a-z0-9.-]+", route["host"]) and not route["host"].endswith(".example.com")
            and 2 <= replicas <= 10 and number >= 1024, "invalid-lab-selection")
    spec = service["spec"]
    addresses = spec.get("clusterIPs", [spec.get("clusterIP")])
    require(name(port_name) and protocol == "TCP" and spec["type"] == "ClusterIP"
            and not spec.get("externalIPs") and isinstance(addresses, list) and 1 <= len(addresses) <= 2
            and spec.get("clusterIP") == addresses[0] and all(name(ip) and ip != "None" for ip in addresses),
            "unexpected-service-exposure")
    require(len({ip_address(ip).version for ip in addresses}) == len(addresses), "invalid-cluster-ips")
    backend = {"name": service["metadata"]["name"], "port": {"name": port_name}}
    path = {"path": "/", "pathType": "Prefix", "backend": {"service": backend}}
    ingress = {"ingressClassName": route["ingressClass"],
               "tls": [{"hosts": [route["host"]], "secretName": route["tlsSecret"]}],
               "rules": [{"host": route["host"], "http": {"paths": [path]}}]}
    live = observed["ingress"]
    identity(live, "Ingress", namespace, route["ingress"])
    require(desired("Ingress", route["ingress"])["spec"] == live["spec"] == ingress, "different-ingress")
    source = {"namespaceSelector": {"matchLabels": {"kubernetes.io/metadata.name": route["ingressNamespace"]}}}
    rule = {"from": [source], "ports": [{"protocol": protocol, "port": number}]}
    policies = {
        "default-deny": {"podSelector": {}, "policyTypes": ["Ingress", "Egress"]},
        "application-ingress": {"podSelector": {"matchLabels": service["spec"]["selector"]},
                                "policyTypes": ["Ingress"], "ingress": [rule]},
    }
    # The approved render may also include the Stage 10 telemetry role's policy pair.
    # Require both in full. An observed name alone never authorizes extra access.
    telemetry = route.get("telemetryPolicies", False)
    require(type(telemetry) is bool, "invalid-telemetry-selection")
    if telemetry:
        for key in ("otel-agent", "application-to-otel"):
            policies[key] = desired("NetworkPolicy", key)["spec"]
    approved = [r["metadata"]["name"] for r in resources
                if r["kind"] == "NetworkPolicy" and r["metadata"].get("namespace") == namespace]
    require(sorted(approved) == sorted(policies), "unexpected-rendered-policies")
    rows = observed["networkPolicies"]
    require(isinstance(rows, list) and len(rows) == len(policies), "unexpected-namespace-policies")
    for key, spec in policies.items():
        policy = one((p for p in rows if p["metadata"]["name"] == key), "missing-or-ambiguous-policy")
        identity(policy, "NetworkPolicy", namespace, key)
        require(desired("NetworkPolicy", key)["spec"] == policy["spec"] == spec, "changed-network-policy")


def serving(plan, observed, resources):
    namespace, workload = plan["namespace"], plan["deployment"]
    require(all(name(plan[k]) for k in ("namespace", "deployment", "service", "container")), "missing-target")

    def desired(kind, key):
        return one((r for r in resources if r["kind"] == kind and r["metadata"].get("namespace") == namespace
                    and r["metadata"]["name"] == key), "missing-or-ambiguous-manifest-object")

    intent = desired("Deployment", workload)
    live, revision, service = (observed[key] for key in ("deployment", "replicaSet", "service"))
    initial = deployment(intent, live)
    expected = intent["spec"].get("replicas", 1)
    require(valid_id(expected), "invalid-replica-count")
    identity(service, "Service", namespace, plan["service"])
    selector = service["spec"]["selector"]
    service_spec = desired("Service", plan["service"])["spec"]
    require(selector and selector == service_spec["selector"] and contains(service_spec, service["spec"])
            and service["spec"].get("publishNotReadyAddresses", False) is False,
            "wrong-service-selector")
    identity(revision, "ReplicaSet", namespace)
    owned_by(revision, live)
    spec = intent["spec"]["template"]["spec"]
    require(contains(intent["spec"]["template"], revision["spec"]["template"]), "wrong-template")
    container = one((c for c in spec["containers"] if c["name"] == plan["container"]), "missing-container")
    ports = backend_ports(service_spec, container)
    require(backend_ports(service["spec"], container) == ports, "wrong-service-port")
    image = container["image"]
    require(name(image) and re.fullmatch(r"[^@\s]+@sha256:[0-9a-f]{64}", image), "mutable-image")
    account = spec["serviceAccountName"]
    require(name(account) and spec["automountServiceAccountToken"] is False, "unqualified-workload-identity")
    nodes = {}
    for node in observed["nodes"]:
        uid = identity(node, "Node", None)
        node_name = node["metadata"]["name"]
        require(node_name not in nodes and uid not in nodes.values()
                and plan["nodeUIDs"][node_name] == uid and ready(node),
                "unconfirmed-node")
        nodes[node_name] = uid
    pods = {}
    for pod in observed["pods"]:
        uid = identity(pod, "Pod", namespace)
        owned_by(pod, revision)
        runtime = pod["spec"]
        require(uid not in pods and runtime["nodeName"] in nodes and ready(pod)
                and pod["status"]["phase"] == "Running" and contains(selector, pod["metadata"]["labels"])
                and runtime["serviceAccountName"] == account and runtime["automountServiceAccountToken"] is False,
                "unconfirmed-pod")
        actual = one((c for c in runtime["containers"] if c["name"] == plan["container"]), "missing-container")
        status = one((c for c in pod["status"]["containerStatuses"] if c["name"] == plan["container"]),
                     "missing-container-status")
        require(backend_ports(service["spec"], actual) == ports, "wrong-application-port")
        require(actual["image"] == image and status["ready"] is True and isinstance(status["state"].get("running"), dict)
                and status["imageID"].removeprefix("docker-pullable://") == image, "unconfirmed-running-image")
        pods[uid] = pod
    require(len(pods) == expected and len({p["metadata"]["name"] for p in pods.values()}) == expected,
            "wrong-pod-population")
    targets(observed["endpointSlices"], service, namespace, pods, ports)
    if "privateRoute" in plan:
        private_route(plan["privateRoute"], observed, desired, service, ports, expected, resources)
    require(initial == deployment(intent, observed["finalDeployment"]), "superseded-deployment")
    return {"readyPods": len(pods), "servingNodes": len({p["spec"]["nodeName"] for p in pods.values()}),
            "routeConfiguration": "matched" if "privateRoute" in plan else "unassessed"}


def evaluate(review, manifest, observation):
    paths = (review, manifest, observation)
    raw, rendered, evidence = inputs = tuple(path.read_bytes() for path in paths)
    plan, observed = parse_json(raw), parse_json(evidence)
    require(plan["approved"] is True and valid_id(plan["maxAgeSeconds"])
            and all(name(plan[k]) for k in ("attempt", "cluster", "writer", "revision"))
            and plan["manifestSHA256"] == sha256(rendered).hexdigest()
            and observed["reviewSHA256"] == sha256(raw).hexdigest()
            and all(plan[k] == observed[k] for k in ("cluster", "writer", "revision"))
            and observed["authorityVerified"] is True and observed["stillCurrent"] is True,
            "unbound-or-unapproved-release")
    resources = [doc for doc in yaml.load_all(rendered, Loader=ManifestLoader) if doc is not None]
    result = serving(plan, observed, resources)
    check_freshness(observed, timestamp(plan["approvedAt"]), plan["maxAgeSeconds"], as_of=datetime.now(timezone.utc))
    require(inputs == tuple(path.read_bytes() for path in paths), "inputs-changed")
    return dict(result, status="matched", reviewSHA256=observed["reviewSHA256"],
                observationSHA256=sha256(evidence).hexdigest(), serviceAcceptance="unassessed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("review", "manifest", "observation"):
        parser.add_argument("--" + key, required=True, type=Path)
    try:
        result = evaluate(**vars(parser.parse_args()))
    except Rejected as error:
        result = {"status": "withheld", "reason": str(error)}
    except (OSError, KeyError, ValueError, TypeError, AttributeError, IndexError, OverflowError, RecursionError, yaml.YAMLError):
        result = {"status": "withheld", "reason": "missing-or-invalid-evidence"}
    print(json.dumps(result, sort_keys=True))
    return int(result["status"] != "matched")


if __name__ == "__main__":
    sys.exit(main())
