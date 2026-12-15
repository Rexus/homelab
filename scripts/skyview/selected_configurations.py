"""Assess selected native inputs and bounded named placements, never a second model."""
from collections import Counter
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
MODEL_ROOT = ROOT / "architecture/model"
HERE = Path(__file__).resolve().parent
CONFIGURATION = "ThreeHostBaseline::configuration"
SYSTEM = "HomelabLogicalArchitecture::context::homelab"
CACHE_REFERENCE = "SoftwareIntakeProductArchitecture::referenceExample"
PUBLICATION_REFERENCE = "SoftwareIntakeProductArchitecture::'Verified publication reference'"
BOOTSTRAP_REFERENCE = "HomelabFoundationReference::'Bootstrap execution host realization'"
CONTROL_DATABASES = {
    "identityDatabase": SYSTEM + "::Identity::'Identity provider'::database",
    "inventoryDatabase": SYSTEM + "::'Operations and recovery'::Inventory::database",
}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def snapshot(models):
    return {p.relative_to(models).as_posix(): p.read_text(encoding="utf-8-sig").replace("\r\n", "\n")
            for p in sorted(models.rglob("*")) if p.suffix in (".sysml", ".kerml")}


def run_json(command, request=None, cwd=ROOT, timeout=300):
    result = subprocess.run(command, input=None if request is None else json.dumps(request),
                            capture_output=True, text=True, cwd=cwd, timeout=timeout)
    require(result.returncode == 0, result.stdout + result.stderr)
    return json.loads(result.stdout)


def queries(configuration=CONFIGURATION, placements=True):
    fields = ["hostCount", "oneHostFailureBudget"]
    for role in ("lab", "services", "control"):
        fields.extend(role + "." + field for field in
                      ("hostCount", "controlPlaneMemberCount", "workerCount", "quorum", "controlPlaneMembersByHost"))
    fields.extend("ceph." + field for field in ("hostCount", "storageHostCount", "storageHostIndices", "osdCountsByHost",
                  "monitorCount", "monitorQuorum", "monitorsByHost", "poolReplicaCount",
                  "minimumReplicasForIO", "replicaCopiesByHost"))
    values = {field: configuration + "::" + field.replace(".", "::") for field in fields}
    collections = {}
    if placements:
        collections = {
            "physical": {"owner": SYSTEM + "::Hardware::'Physical servers'", "feature": "hosts"},
            "runtime": {"owner": "PlatformProductArchitecture::virtualization", "feature": "hosts"},
            "storage": {"owner": "PlatformProductArchitecture::replicatedBlock", "feature": "storageHosts",
                        "memberReferences": ["monitors"]},
            "monitors": {"owner": "PlatformProductArchitecture::replicatedBlock", "feature": "monitors"},
        }
        for role, name in (("lab", "Lab KaaS"), ("services", "Services KaaS"), ("control", "Control KaaS")):
            collections[role] = {"owner": SYSTEM + "::'" + name + "'", "feature": "controlPlaneMembers"}
        for name in (*CONTROL_DATABASES, "secretService"):
            collections[name] = {"owner": "ControlServicesProductArchitecture::" + name, "feature": "members"}
        values["postgresMemberCount"] = "ThreeHostBaseline::postgresMemberCount"
        collections["cache"] = {"owner": CACHE_REFERENCE, "feature": "members",
                                "sharedDefinition": "SoftwareIntakeProductArchitecture::VirtualCacheGuest"}
        values["cache.fullClone"] = "PlatformProductArchitecture::TemplateDerivedLinuxGuest::fullClone"
        values["cache.memberCount"] = CACHE_REFERENCE + "::memberCount"
        for name, owner in CONTROL_DATABASES.items():
            collections[name + "Logical"] = {"owner": owner, "feature": "members"}
            for subject in (name, name + "Logical"):
                values[subject + ".memberCount"] = collections[subject]["owner"] + "::memberCount"
    request = {"values": values, "collections": collections}
    if placements:
        request["guestProfile"] = {
            "templateType": "PlatformGuestTemplates::ManagedLinuxTemplate",
            "template": "PlatformGuestTemplates::'Approved managed Linux template'",
            "cloneMode": values["cache.fullClone"],
            "sourceRole": "PlatformProductArchitecture::TemplateDerivedLinuxGuest::sourceTemplate",
            "diskRole": "PlatformProductArchitecture::LinuxScsiTemplate::sourceDisk",
            "manualGuest": BOOTSTRAP_REFERENCE + "::'boot-1 · manual full clone'",
            "manualSource": BOOTSTRAP_REFERENCE + "::'Approved manual Linux template'",
            "osType": "PlatformGuestTemplates::ManagedLinuxGuestOperatingSystem",
            "service": "QEMU guest agent",
            "consumers": {
                "cache": {"source": CACHE_REFERENCE + "::'Approved Linux clone source'",
                          "os": "SoftwareIntakeProductArchitecture::VirtualCacheGuest::'Linux guest OS'"},
                "publication": {"source": PUBLICATION_REFERENCE + "::'Approved Linux clone source'",
                                "os": PUBLICATION_REFERENCE + "::'intake-1'::'Linux guest OS'"},
            },
        }
    return request


def parameter(inspection, name, sequence=False):
    item = inspection["parameters"][name]
    require(item["selected"], "Required native parameter is unselected: " + name)
    values = item["values"]
    require(all(type(value) is int for value in values), "Expected native integer values: " + name)
    if sequence:
        return values
    require(len(values) == 1, "Expected one native scalar: " + name)
    return values[0]


def obligations(inspection=None, configuration=CONFIGURATION):
    """Call the owning native predicates on feature paths, without copying their formulas."""
    result = {"platformCounts": "PlatformConfiguration::PlatformCounts(" + configuration
              + ".hostCount, " + configuration + ".oneHostFailureBudget)"}
    pending = []
    if configuration == CONFIGURATION:
        result["hostHaPopulation"] = f"HomelabRecoveryRequirements::HighAvailabilityPopulation({configuration}.hostCount)"
        result["cacheDeployment"] = (
            f"{CACHE_REFERENCE}.requireVmRedundancy and "
            f"HomelabRecoveryRequirements::VmDeploymentAllowed({CACHE_REFERENCE}.memberCount, "
            f"{CACHE_REFERENCE}.requireVmRedundancy)")
    for role in ("lab", "services", "control"):
        subject = configuration + "." + role
        result[role + "QuorumPlacement"] = "PlatformConfiguration::EvaluateQuorumPlacement(" + ", ".join(
            (configuration + ".hostCount", subject + ".controlPlaneMemberCount", subject + ".quorum",
             subject + ".controlPlaneMembersByHost")) + ")"
        if configuration == CONFIGURATION:
            label = {"lab": "Lab KaaS", "services": "Services KaaS", "control": "Control KaaS"}[role]
            population = "HomelabLogicalArchitecture::context.homelab.'" + label + "'"
            result[role + "PopulationBinding"] = population + ".controlPlaneMemberCount == " + subject + ".controlPlaneMemberCount"
        if inspection is None or inspection["parameters"][role + ".workerCount"]["selected"]:
            result[role + "Counts"] = "PlatformConfiguration::KaasCounts(" + ", ".join(
                (configuration + ".hostCount", subject + ".controlPlaneMemberCount", subject + ".workerCount")) + ")"
        else:
            pending.append(role + ".workerCount")
    ceph = configuration + ".ceph"
    result["cephMonitorPlacement"] = "PlatformConfiguration::EvaluateQuorumPlacement(" + ", ".join(
        (configuration + ".hostCount", ceph + ".monitorCount", ceph + ".monitorQuorum", ceph + ".monitorsByHost")) + ")"
    result["cephReplicaPlacement"] = "PlatformConfiguration::EvaluateReplicaPlacement(" + ", ".join(
        (configuration + ".hostCount", ceph + ".storageHostCount", ceph + ".storageHostIndices",
         ceph + ".poolReplicaCount", ceph + ".minimumReplicasForIO", ceph + ".replicaCopiesByHost")) + ")"
    if inspection is None or inspection["parameters"]["ceph.osdCountsByHost"]["selected"]:
        result["cephOsdCounts"] = "PlatformConfiguration::EvaluateOsdCounts(" + ceph + ".storageHostCount, " + ceph + ".osdCountsByHost)"
    else:
        pending.append("ceph.osdCountsByHost")
    return result, sorted(pending)


def check_cache_network_bindings(bindings, keyed):
    """Follow the selected pair's declared OS address and keepalived bindings by native identity."""
    def path(features):
        return tuple(item.get("id") or item["name"] for item in features)

    for member, name in keyed.items():
        slot = member.removeprefix("HL-PRODUCT-CACHE-")
        expected = {
            ("HL-CACHE-HOST-IP",): ("HL-CACHE-EXTERNAL-EDGE", "HL-CACHE-IP-" + slot),
            ("HL-CACHE-KEEPALIVED", "SoftwareIntakeProductArchitecture::KeepalivedProcess::advertisedEndpoint"):
                (CACHE_REFERENCE + "::listener",),
        }
        actual = [(source[2:], path(binding["target"])) for binding in bindings
                  if (source := path(binding["source"]))[:2] == (member, "HL-CACHE-OS")
                  and source[2:] in expected]
        require(len(actual) == len(expected) and dict(actual) == expected,
                "Missing, duplicate or wrong cache network binding for " + name)


def placement_consistency(inspection):
    """Compare graph membership/bindings with selected vectors; failure policy stays native."""
    collections = inspection["collections"]
    members = {key: [item["name"] for item in value["members"]] for key, value in collections.items()}
    for key, names in members.items():
        require(names and len(names) == len(set(names)), "Missing/duplicate native collection membership: " + key)
    physical = members["physical"]
    require(collections["physical"]["ordered"], "Physical host slots must have native ordered semantics")
    require(collections["storage"]["ordered"], "Storage host slots must have native ordered semantics")
    require(len(physical) == parameter(inspection, "hostCount"), "Physical membership/count mismatch")
    require(len(members["runtime"]) == len(physical), "Runtime/physical membership mismatch")
    require(len(members["cache"]) == parameter(inspection, "cache.memberCount"),
            "Cache membership/count mismatch")
    cache_ids = [member["id"] for member in collections["cache"]["members"]]
    keyed = {item["id"]: item["name"] for item in collections["cache"]["members"]}
    require(keyed == {f"HL-PRODUCT-CACHE-{index}": f"{CACHE_REFERENCE}::'cache-{index}'"
                      for index in (1, 2)}, "Cache reference keys or IDs differ from the selected pair")
    check_cache_network_bindings(inspection["bindings"], keyed)
    shared = collections["cache"]["sharedFeatures"]
    require(set(inspection["guestProfile"]) == {"cache", "publication"}, "Missing managed Linux consumer")
    mode = inspection["parameters"]["cache.fullClone"]
    require(set(shared) == set(cache_ids) and mode["selected"] and len(mode["values"]) == 1
            and mode["values"][0] is True,
            "Every selected template-derived Linux guest must inherit the full-clone selection")
    count_features = {"physical": "ServerEquipmentGroup::hostCount", "runtime": "ProxmoxVirtualization::hostCount",
                      "cache": "VmBackedService::memberCount",
                      "storage": "CephReplicatedBlockService::storageHostCount", "monitors": "CephReplicatedBlockService::monitorCount",
                      **{role: "KubernetesService::controlPlaneMemberCount" for role in ("lab", "services", "control")}}
    for role in CONTROL_DATABASES:
        count_features[role] = "ReplicatedControlService::memberCount"
        count_features[role + "Logical"] = "ControlRelationalService::memberCount"
        for subject in (role, role + "Logical"):
            require(len(members[subject]) == parameter(inspection, subject + ".memberCount")
                    == parameter(inspection, "postgresMemberCount"),
                    "Database membership/count mismatch: " + subject)
    for role, expected in count_features.items():
        require(any(name.endswith("::" + expected) for name in collections[role]["multiplicityUpperBoundReferences"]),
                "Native collection multiplicity is not bound to its count parameter: " + role)
    allocations = inspection["allocations"]

    def contextual_path(collection, member):
        return [item["name"] for item in collections[collection]["ownerChain"]] + [member]

    def destination(member, source_collection, target_collection):
        expected_source = contextual_path(source_collection, member)
        matching = [a for a in allocations if [item["name"] for item in a["source"]] == expected_source]
        require(len(matching) == 1, "Missing/ambiguous native allocation: " + member)
        target = matching[0]["target"]
        require(target[-1]["name"] in members[target_collection]
                and [item["name"] for item in target] == contextual_path(target_collection, target[-1]["name"]),
                "Allocation has wrong context/target: " + member)
        return target[-1]["name"]

    runtime = {member: destination(member, "runtime", "physical")
               for member in members["runtime"]}
    require(len(set(runtime.values())) == len(physical), "Runtime allocations are not one per physical host")
    vectors, member_hosts = {}, {}
    for role in ("lab", "services", "control"):
        require(len(members[role]) == parameter(inspection, role + ".controlPlaneMemberCount"),
                "Control-plane membership/count mismatch: " + role)
        mapping = {member: runtime[destination(member, role, "runtime")]
                   for member in members[role]}
        count = Counter(mapping.values())
        vectors[role] = [count[host] for host in physical]
        require(vectors[role] == parameter(inspection, role + ".controlPlaneMembersByHost", True),
                "Selected vector disagrees with resolved native allocations: " + role)
        member_hosts.update(mapping)
    storage = {member: runtime[destination(member, "storage", "runtime")]
               for member in members["storage"]}
    require(len(storage) == parameter(inspection, "ceph.storageHostCount"), "Storage membership/count mismatch")
    indices = [physical.index(storage[member]) + 1 for member in members["storage"]]
    require(indices == parameter(inspection, "ceph.storageHostIndices", True), "Storage host indices/allocation mismatch")
    monitor_hosts = {}
    for host, reference in collections["storage"]["memberReferences"].items():
        for monitor in reference["monitors"]:
            name = monitor["name"]
            require(name in members["monitors"] and name not in monitor_hosts, "Missing/duplicate monitor placement")
            monitor_hosts[name] = storage[host]
    require(set(monitor_hosts) == set(members["monitors"]), "Unplaced monitor membership")
    require(len(monitor_hosts) == parameter(inspection, "ceph.monitorCount"), "Monitor membership/count mismatch")
    count = Counter(monitor_hosts.values())
    vectors["cephMonitors"] = [count[host] for host in physical]
    require(vectors["cephMonitors"] == parameter(inspection, "ceph.monitorsByHost", True), "Monitor vector/placement mismatch")
    stateful = {}
    for role in ("identityDatabase", "inventoryDatabase", "secretService"):
        mapping = {}
        for member in members[role]:
            matching = [a for a in collections[role]["inheritedAllocations"] if a["source"][-1]["name"] == member]
            require(len(matching) == 1, "Missing/ambiguous contextual stateful allocation: " + member)
            target = matching[0]["target"]
            require(target[-1]["name"] in members["control"]
                    and [item["name"] for item in target] == contextual_path("control", target[-1]["name"]),
                    "Stateful allocation does not target selected Control membership")
            mapping[member] = member_hosts[target[-1]["name"]]
        require(len(set(mapping.values())) == len(mapping), "Selected stateful members share a physical host: " + role)
        stateful[role] = len(mapping)
    return {"status": "passed", "scope": "ThreeHostBaseline collections and allocations, cache membership, manual and managed Linux reuse",
            "manualLinuxClone": inspection["manualClone"],
            "managedLinuxReuse": inspection["guestProfile"],
            "cacheMemberIds": sorted(cache_ids),
            "cacheSharedFeatures": {key: sorted(fields) for key, fields in shared.items()},
            "collectionSizes": {key: len(value) for key, value in sorted(members.items())},
            "observedVoterVectors": vectors, "observedStorageHostIndices": indices,
            "nativeMultiplicityUpperBoundReferences": {role: collections[role]["multiplicityUpperBoundReferences"]
                                                       for role in sorted(count_features)},
            "statefulHostSeparatedMemberCounts": stateful,
            "arbitraryTopologyPlacementQualification": "not assessed",
            "runtimePlacementOrCapacityQualification": "not assessed"}


def host_count_bindings(inspection):
    """Inspect declared equations; the expression evaluator is not a structural binding solver."""
    root = "PlatformConfiguration::PlatformConfiguration"
    checked = []
    for role in ("lab", "services", "control", "ceph"):
        kind = "CephConfiguration" if role == "ceph" else "KaasConfiguration"
        expected = [root + "::" + role, "PlatformConfiguration::" + kind + "::hostCount"]
        matches = [binding for binding in inspection["bindings"]
                   if [item["name"] for item in binding["source"]] == expected
                   and [item["name"] for item in binding["target"]] == [root + "::hostCount"]]
        require(len(matches) == 1, "Missing/ambiguous native host-count binding: " + role)
        selected = inspection["parameters"][role + ".hostCount"]
        if selected["selected"]:
            require(parameter(inspection, role + ".hostCount") == parameter(inspection, "hostCount"),
                    "Selected override conflicts with native host-count binding: " + role)
        checked.append(role)
    return {"status": "passed", "roles": checked,
            "scope": "Resolved declared host-count BindingConnectors and absence of conflicting selected scalar values; not general structural execution"}


def assess_selected(args, *, part_owners=()):
    """Return deterministic publication summary; full current attempt stays outside the manifest."""
    report_path = Path(getattr(args, "report", None) or ROOT / ".tmp/skyview/selected-configuration.json")
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.unlink(missing_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    work = ROOT / ".tmp/skyview/selected-configuration" / stamp
    work.mkdir(parents=True)
    configuration = getattr(args, "configuration", None) or CONFIGURATION
    placements = not getattr(args, "predicates_only", False)
    summary = {"status": "failed", "scope": "Selected specified native predicates and bounded declared placement consistency"
               if placements else "Analytical selected native parameter predicates only; no population/placement qualification",
               "selectedConfiguration": configuration, "completeConfigurationQualification": "not established"}
    report = {"checkedAtUTC": stamp, "evidenceDirectory": str(work), "summary": summary}
    try:
        require(sys.platform == "linux", "Run native assessment in Linux")
        require(all(part.isidentifier() for part in configuration.split("::")), "Use a simple qualified native configuration name")
        require(not placements or configuration == CONFIGURATION, "Named placement assessment supports ThreeHostBaseline only")
        binary, home, adapter = args.skyview, Path(args.toolchain), Path(args.adapter)
        lock = json.loads((HERE / "toolchain.lock.json").read_bytes())
        tool = run_json([binary, "version", "-json"])
        standards = run_json([binary, "standards-info", "-toolchain", str(home)])
        require(all(tool.get(k) == lock["skyview"][k] for k in ("revision", "sourceState", "executableSHA256")), "Wrong evaluator launcher pin")
        require(standards["state"] == "verified" and standards["lockSHA256"] == lock["standardsLockSHA256"], "Wrong standards pin")
        require(sha(adapter.read_bytes()) == standards["adapterSHA256"], "Wrong native adapter source pin")
        code_paths = (Path(__file__), HERE / "check_configurations.py", HERE / "InspectConfiguration.java", adapter)
        code_hashes = {path.name: sha(path.read_bytes()) for path in code_paths}
        models = Path(getattr(args, "models", None) or MODEL_ROOT)
        files = snapshot(models)
        hashes = {path: sha(text.encode()) for path, text in files.items()}
        source_hash = sha(json.dumps(hashes, sort_keys=True, separators=(",", ":")).encode())
        expressions, _ = obligations(configuration=configuration)
        extra_checks = getattr(args, "native_checks", {}) or {}
        expressions.update(extra_checks)
        optional = {role + "Counts": role + ".workerCount" for role in ("lab", "services", "control")}
        optional["cephOsdCounts"] = "ceph.osdCountsByHost"
        request = {"files": files, **queries(configuration, placements), "nativeObligations": {
            name: {"expression": expression, "requires": [optional[name]] if name in optional else []}
            for name, expression in expressions.items()}}
        request["multiplicities"] = getattr(args, "multiplicity_queries", {}) or {}
        if part_owners:
            request["partOwners"] = sorted(part_owners)
        (work / "request.json").write_text(json.dumps(request, indent=2) + "\n")
        # Compile the untouched pinned adapter beside this read-only AST projection; never edit the app.
        with tempfile.TemporaryDirectory(prefix="homelab-selected-native-") as compiled:
            build = subprocess.run(["javac", "-cp", str(home / "kernel.jar"), "-d", compiled,
                                    str(adapter), str(HERE / "InspectConfiguration.java")],
                                   capture_output=True, text=True, timeout=90)
            require(build.returncode == 0, build.stdout + build.stderr)
            command = ["java", "-Xmx1g", "-Dfile.encoding=UTF-8", "-Djdk.serialFilter=!*", "-cp",
                       str(home / "kernel.jar") + os.pathsep + compiled, "InspectConfiguration", str(home / "sysml.library")]
            inspection = run_json(command, request, Path(compiled))
        (work / "inspection.json").write_text(json.dumps(inspection, indent=2) + "\n")
        if part_owners:
            summary["ownedParts"] = inspection["ownedParts"]
        expressions, pending = obligations(inspection, configuration)
        expressions.update(extra_checks)
        require(list(expressions) == inspection["activeObligations"], "Native assessment skipped or reordered an obligation")
        native = inspection["nativeResult"]
        (work / "native-result.json").write_text(json.dumps(native, indent=2) + "\n")
        require(not native.get("evaluationError") and type(native.get("value")) is int,
                "Native selected evaluation was invalid/unavailable")
        mask = native["value"]
        require(0 <= mask < 1 << len(expressions), "Unexpected native result mask")
        outcomes = {name: bool(mask & (1 << i)) for i, name in enumerate(expressions)}
        summary.update({"modelSourcesSHA256": source_hash, "modelFiles": len(files),
                        "sourceHashes": hashes, "nativeOutcomes": outcomes, "unselectedFields": pending,
                        "selectedParameters": {name: item.get("values") for name, item in inspection["parameters"].items()},
                        "declaredMultiplicityBindings": inspection["multiplicities"],
                        "qualification": "partial-selected-inputs" if pending else "specified-input-predicates",
                        "tool": {k: tool[k] for k in ("revision", "executableSHA256")},
                        "standardsLockSHA256": standards["lockSHA256"], "adapterSHA256": standards["adapterSHA256"],
                        "runtimeSHA256": standards["runtimeSHA256"],
                        "driverSHA256": code_hashes["selected_configurations.py"],
                        "entrypointSHA256": code_hashes["check_configurations.py"],
                        "inspectionHelperSHA256": code_hashes["InspectConfiguration.java"]})
        summary["declaredHostCountBindings"] = host_count_bindings(inspection)
        require(all(outcomes.values()), "Selected native predicates rejected: " + ", ".join(k for k, v in outcomes.items() if not v))
        summary["placementConsistency"] = placement_consistency(inspection) if placements else {
            "status": "not assessed", "scope": "Parameter eligibility does not construct or qualify arbitrary populations/placements"}
        require(snapshot(models) == files, "Model sources changed during selected assessment")
        require({path.name: sha(path.read_bytes()) for path in code_paths} == code_hashes,
                "Assessment driver/helper changed during execution")
        after_standards = run_json([binary, "standards-info", "-toolchain", str(home)])
        require(after_standards["state"] == "verified" and all(after_standards[key] == standards[key]
                for key in ("lockSHA256", "adapterSHA256", "runtimeSHA256")),
                "Native standards/runtime changed during assessment")
        require(sha(Path(binary).read_bytes()) == tool["executableSHA256"], "Pinned launcher changed during assessment")
        summary["allMaterialToolInputsUnchanged"] = True
        summary["status"] = "passed"
    except (RuntimeError, OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired) as error:
        report["error"] = str(error)
    report_path.write_text(json.dumps(report, indent=2) + "\n")
    (work / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    print(summary["status"].upper() + ": selected native assessment; report: " + str(report_path), flush=True)
    return summary
