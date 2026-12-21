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
MAINTENANCE = "FourHostMaintenance::configuration"
SYSTEM = "HomelabLogicalArchitecture::context::homelab"
CACHE_REFERENCE = "SoftwareIntakeProductArchitecture::referenceExample"
CACHE_COUNT = "SoftwareIntakeProductArchitecture::CacheService::memberCount"
SERVICE_COUNT = "HomelabRecoveryRequirements::VmBackedService::memberCount"
PUBLICATION_REFERENCE = "SoftwareIntakeProductArchitecture::'Verified publication reference'"
BOOTSTRAP_REFERENCE = "BootstrapProductArchitecture::'Bootstrap execution host realization'"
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


def native_timeout(default):
    """Allow a busy local machine more time for a complete native pass."""
    minutes = os.environ.get("HOMELAB_NATIVE_TIMEOUT_MINUTES")
    if minutes is None:
        return default
    require(minutes.isascii() and minutes.isdecimal() and 1 <= int(minutes) <= 60,
            "HOMELAB_NATIVE_TIMEOUT_MINUTES must be a whole number from 1 through 60")
    return max(default, 60 * int(minutes))


def run_json(command, request=None, cwd=ROOT, timeout=300):
    result = subprocess.run(command, input=None if request is None else json.dumps(request),
                            capture_output=True, text=True, cwd=cwd, timeout=timeout)
    require(result.returncode == 0, result.stdout + result.stderr)
    return json.loads(result.stdout)


# Bounded selectors for existing product examples. No site VMIDs, source revisions or
# permission to use the delegated writer are inferred from an architectural reference.
CLONE_EXAMPLES = (
    ("IdentityProductArchitecture::'Identity deployment reference'",
     "Approved Enterprise Linux clone source", ("idm-1 · FreeIPA primary", "idm-2 · FreeIPA CA replica")),
    ("HomelabIssuerProductArchitecture::'Infrastructure issuer reference'",
     "Approved Debian 12 amd64 clone source", ("ca-1",)),
    ("VaultServerDeploymentProfiles::'Dedicated Vault VM'",
     "Approved Red Hat-family clone source", ("vault-1",)),
    ("IndependentOperationsProductArchitecture::'Protected logging reference path'",
     "Approved EL10 clone source", ("log-1", "log-2 / optional")),
    ("IndependentOperationsProductArchitecture::'Independent monitoring placement reference'",
     "Approved RedHat-family clone source", ("mon-1",)),
    ("GitLabStandaloneVmRealization::'Standalone GitLab VM reference'",
     "Approved Red Hat-family clone source", ("git-1",)),
    ("PodmanRunnerVmRealization::'General Podman runner reference'",
     "Approved Red Hat-family clone source", ("runner-1",)),
    ("HomelabDeliveryReferenceConfigurations::'Build execution boundaries'",
     "Approved Enterprise Linux clone source", ("iac-1 / trusted runner option",)),
    ("GuestProvisioningInputs::'Lab VM provisioning input example'",
     "Approved Linux clone source", ("lab-2 · guide example",)),
)


def queries(configuration=CONFIGURATION, placements=True):
    fields = ["hostCount", "oneHostFailureBudget"]
    for role in ("lab", "services", "control"):
        fields.extend(role + "." + field for field in
                      ("hostCount", "controlPlaneMemberCount", "workerCount", "quorum", "controlPlaneMembersByHost"))
    fields.extend("ceph." + field for field in ("hostCount", "storageHostCount", "storageHostIndices", "osdCountsByHost",
                  "monitorCount", "monitorQuorum", "monitorsByHost", "managerCount", "managersByHost", "poolReplicaCount",
                  "minimumReplicasForIO", "replicaCopiesByHost"))
    values = {field: configuration + "::" + field.replace(".", "::") for field in fields}
    collections = {}
    if placements:
        values["maintenance.hostCount"] = MAINTENANCE + "::hostCount"
        values["vmDisk.className"] = "PlatformProductArchitecture::defaultVmDisks::className"
        values["vmDisk.datastoreId"] = "FourHostMaintenance::sharedVmDisks::datastoreId"
        values["vmDisk.localDatastoreId"] = "FourHostMaintenance::localDatastoreId"
        values["vmDisk.importDatastoreId"] = "FourHostMaintenance::templateImports::datastoreId"
        for field in fields:
            if field.startswith("ceph."):
                values["maintenance." + field] = MAINTENANCE + "::" + field.replace(".", "::")
        collections = {
            "maintenancePhysical": {"owner": "FourHostMaintenance::servers", "feature": "hosts",
                                    "sharedDefinition": "PlatformLogicalArchitecture::ServerEquipment"},
            "maintenanceRuntime": {"owner": "FourHostMaintenance::runtimes", "feature": "hosts",
                                   "sharedDefinition": "PlatformProductArchitecture::ProxmoxHostRuntime"},
            "physical": {"owner": SYSTEM + "::Hardware::'Physical servers'", "feature": "hosts"},
            "runtime": {"owner": "PlatformProductArchitecture::virtualization", "feature": "hosts"},
            "storage": {"owner": "PlatformProductArchitecture::replicatedBlock", "feature": "storageHosts"},
            "productStorage": {"owner": "FourHostMaintenance::storage", "feature": "storageHosts"},
            "monitors": {"owner": "PlatformProductArchitecture::replicatedBlock", "feature": "monitors"},
        }
        for role, name in (("lab", "Lab KaaS"), ("services", "Services KaaS"), ("control", "Control KaaS")):
            collections[role] = {"owner": SYSTEM + "::'" + name + "'", "feature": "controlPlaneMembers"}
        for name in (*CONTROL_DATABASES, "secretService"):
            collections[name] = {"owner": "ControlServicesProductArchitecture::" + name, "feature": "members"}
        values["postgresMemberCount"] = "ThreeHostBaseline::postgresMemberCount"
        collections["cache"] = {"owner": CACHE_REFERENCE, "feature": "members",
                                "countRefinement": {"base": SERVICE_COUNT, "refined": CACHE_COUNT},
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
            "examples": {
                f"{owner}::'{key}'": f"{owner}::'{source}'"
                for owner, source, keys in CLONE_EXAMPLES for key in keys
            },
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
        result["hostHaPopulation"] = (
            f"HomelabRecoveryRequirements::HighAvailabilityPopulation({configuration}.hostCount) and "
            f"PlatformConfiguration::TopologyAllowed(false, {configuration}.hostCount, {configuration}.hostCount) and "
            f"not HomelabRecoveryRequirements::HighAvailabilityPopulation({configuration}.hostCount - 1)")
        result["maintenanceHostPopulation"] = (
            f"PlatformConfiguration::PlatformCounts({MAINTENANCE}.hostCount, {MAINTENANCE}.oneHostFailureBudget) and "
            f"HomelabRecoveryRequirements::HostMaintenancePopulation({MAINTENANCE}.hostCount) and "
            f"PlatformConfiguration::TopologyAllowed(true, {MAINTENANCE}.hostCount, {MAINTENANCE}.hostCount) and "
            f"not HomelabRecoveryRequirements::HostMaintenancePopulation({MAINTENANCE}.hostCount - 1)")
        # Group related checks within the pinned evaluator's integer result mask.
        product = MAINTENANCE + ".ceph"
        result["maintenanceHostPopulation"] += (
            f" and PlatformConfiguration::EvaluateOsdCounts({product}.storageHostCount, {product}.osdCountsByHost)"
            f" and PlatformConfiguration::ManagerPair({MAINTENANCE}.hostCount, {product}.managerCount, {product}.managersByHost)"
            f" and PlatformConfiguration::EvaluateQuorumPlacement({MAINTENANCE}.hostCount, {product}.monitorCount,"
            f" {product}.monitorQuorum, {product}.monitorsByHost)"
            f" and PlatformConfiguration::EvaluateReplicaPlacement({MAINTENANCE}.hostCount, {product}.storageHostCount,"
            f" {product}.storageHostIndices, {product}.poolReplicaCount, {product}.minimumReplicasForIO,"
            f" {product}.replicaCopiesByHost)")
        result["cacheDeployment"] = (
            f"{CACHE_REFERENCE}.requireVmRedundancy and "
            f"HomelabRecoveryRequirements::VmDeploymentAllowed({CACHE_REFERENCE}.memberCount, "
            f"{CACHE_REFERENCE}.requireVmRedundancy)")
        # Check the inherited Platform settings in each selected service context.
        counts = {"cache": f"{CACHE_REFERENCE}.memberCount"}
        counts.update({role: f"{configuration}.{role}.controlPlaneMemberCount"
                       for role in ("control", "lab", "services")})
        for key, rule in {
            "cache": f"{CACHE_REFERENCE}.'Keep Separate'",
            "control": "ControlKaasTalosReference::'Signed Control starter example'.voterSeparation",
            "lab": "TalosKaasMemberRealization::'Lab Talos reference runtime'.voterSeparation",
            "services": "TalosKaasMemberRealization::'Services Talos reference runtime'.voterSeparation",
            "directory": "IdentityProductArchitecture::'Identity deployment reference'.'Directory separation'",
            "api": "HomelabPrivateApiEndpoint::'Private Control API reference'.'Private API gateway separation'",
            "edge": "HomelabAccessProductArchitecture::'Public edge reference'.'Public edge separation'",
        }.items():
            count = counts.get(key, f"{rule}.resourceCount")
            result[key + "HostSeparation"] = (
                f"ProxmoxHaBehavior::SeparateGroupFits({count}, {configuration}.hostCount) and "
                f"ProxmoxHaBehavior::RequiredGroupSettings({rule}.enrollmentRequired, "
                f"{rule}.requestedState, {rule}.enabled, {rule}.affinity)")
    for role in ("lab", "services", "control"):
        subject = configuration + "." + role
        result[role + "VoterSeparation"] = "PlatformConfiguration::SeparateVmPlacement(" + ", ".join(
            (configuration + ".hostCount", subject + ".controlPlaneMemberCount",
             subject + ".controlPlaneMembersByHost")) + ")"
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
    manager_rule = "ManagerPair" if configuration == CONFIGURATION else "ManagerPlacement"
    result["cephMonitorPlacement"] += (
        f" and PlatformConfiguration::{manager_rule}({configuration}.hostCount, {ceph}.managerCount, {ceph}.managersByHost)")
    result["cephReplicaPlacement"] = "PlatformConfiguration::EvaluateReplicaPlacement(" + ", ".join(
        (configuration + ".hostCount", ceph + ".storageHostCount", ceph + ".storageHostIndices",
         ceph + ".poolReplicaCount", ceph + ".minimumReplicasForIO", ceph + ".replicaCopiesByHost")) + ")"
    if inspection is None or inspection["parameters"]["ceph.osdCountsByHost"]["selected"]:
        result["cephOsdCounts"] = "PlatformConfiguration::EvaluateOsdCounts(" + ceph + ".storageHostCount, " + ceph + ".osdCountsByHost)"
    else:
        pending.append("ceph.osdCountsByHost")
    return result, sorted(pending)


def path(features):
    return tuple(item.get("id") or item["name"] for item in features)


def check_host_vlans(inspection):
    """Compare selected Linux device names with the native bridges and bound Fabric segments."""
    rows = inspection["hostVlans"]
    for role, segment in (("MGMT-VLAN", "HOST-MANAGEMENT"), ("QUORUM-VLAN", "COROSYNC"),
                          ("COROSYNC-SECONDARY", "COROSYNC-SECONDARY"),
                          ("CEPH-PUBLIC-VLAN", "CEPH-CLIENT"), ("CEPH-CLUSTER-VLAN", "CEPH-REPLICATION")):
        key = "HL-UNDERLAY-" + role
        require(key in rows and rows[key].get("network") == "HL-NET-" + segment,
                f"{key} must reference its shared network segment")
    for key, row in rows.items():
        tags = row.get("tag", [])
        require(len(tags) == 1 and type(tags[0]) is int and 1 <= tags[0] <= 4094,
                f"{key} requires one usable network tag")
        expected = f"{row['bridge']}.{tags[0]}"
        require(row.get("name") == expected, f"{key} must be named {expected} for its bridge and network")
    primary = rows["HL-UNDERLAY-QUORUM-VLAN"]
    secondary = rows["HL-UNDERLAY-COROSYNC-SECONDARY"]
    require(primary["explicitUnitMultiplicity"] and secondary["explicitUnitMultiplicity"],
            "Both Corosync VLANs and their network selections must be required [1]")
    require(primary["bridge"] != secondary["bridge"] and primary["bond"] == "HL-UNDERLAY-BOND0"
            and secondary["bond"] == "HL-UNDERLAY-BOND1",
            "Corosync requires distinct bridges on the fabric and storage bonds")
    require(len({row["tag"][0] for row in rows.values()}) == len(rows),
            "Switched host networks must use distinct Fabric VLAN tags")
    return rows


def check_protected_groups(inspection):
    """Follow each rule back to Platform and each population to the owning consumer."""
    groups = inspection["protectedGroups"]
    provider = "HL-PROXMOX-PROTECTED-GROUPS"
    require(groups.get(provider, {}).get("composite") and
            groups[provider]["owner"] == "PlatformProductArchitecture::ProxmoxVirtualization",
            "Proxmox must own the protected VM groups")
    talos = "TalosKaasMemberRealization::TalosClusterRuntime::"
    bound = {
        "HL-CACHE-HA-RULE": ("HL-CACHE-MEMBERS", CACHE_COUNT),
        "HL-TALOS-VOTER-HA-RULE": ("HL-TALOS-KAAS-CONTROL-PLANES", talos + "controlPlaneCount"),
    }
    # Each named example owns one VM function except the dedicated observability
    # profile, which has three independently protected roles in the same context.
    by_role = {f"HL-{role}-HA-RULE": f"HL-OBS-VM-{role}-" for role in ("OTEL", "METRIC", "SEARCH")}
    named = {"HL-CONTROL-VOTER-HA-RULE", "HL-IDM-HA-RULE", "HL-API-HA-RULE", "HL-EDGE-HA-RULE", *by_role}
    require(set(groups) == {provider, *bound, *named}, "Missing or unreviewed protected VM group")
    for key in sorted(set(groups) - {provider}):
        record = groups[key]
        source = talos + "execution" if key == "HL-TALOS-VOTER-HA-RULE" else "HL-PRODUCT-PROXMOX"
        require(not record["composite"] and [path(p) for p in record["providers"]] == [(source, provider)],
                f"{key} must reference a Platform-owned rule")
        if key in named:
            ids = [row["id"] for row in record.get("members", [])]
            expected_guests = [guest for guest in record.get("guests", []) if guest.startswith(by_role.get(key, ""))]
            require(ids and sorted(ids) == expected_guests and record.get("count") == [len(ids)]
                    and len(ids) == len(set(ids)),
                    f"{key} requires the entire named VM group")
            continue
        rule = "ProxmoxHaBehavior::KeepSeparateRule::"
        members, count = bound[key]
        expected = {(rule + "resources",): (members,), (rule + "resourceCount",): (count,)}
        actual = [(source[1:], path(b["target"])) for b in inspection["bindings"]
                  if (source := path(b["source"]))[0] == key]
        require(len(actual) == len(expected) and dict(actual) == expected,
                f"{key} must bind the entire service collection and count")
    return sorted(set(groups) - {provider})


def check_cache_bindings(bindings, keyed):
    """Follow the selected deployment's guest network bindings."""
    for member, name in keyed.items():
        slot = member.removeprefix("HL-PRODUCT-CACHE-")
        # The overview and shared guest detail must identify the same NIC connection.
        overview = (f"HL-CACHE-{slot}-EDGE-ATTACHMENT",)
        attachments = [path(binding["target"]) for binding in bindings if path(binding["source"]) == overview]
        require(attachments == [(member, "HL-CACHE-SDN-LINK")],
                "Missing, duplicate or wrong cache SDN attachment for " + name)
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


def vm_disk_backing(inspection):
    """Resolve the Linux class, Talos direct ID and RBD supplier through the selected occurrences."""
    datastore = ("HL-PROXMOX-SHARED-STORE",)
    linux = ("HL-VM-DISK-DEFAULT", "PlatformProductArchitecture::VmDiskStorageClass::datastore")
    for source, target in ((linux, datastore), (("HL-GITLAB-VM-DISK-PROVIDER",), linux),
                           (("HL-TALOS-REFERENCE-SHARED-STORE",), datastore),
                           (("HL-TEMPLATE-IMAGE-STORE",), ("HL-PROXMOX-CEPHFS-IMPORT",)),
                           (("HL-MAINT-RUNTIMES", "HL-PRODUCT-GUEST-DISK",
                             "PlatformProductArchitecture::ProxmoxDatastore::datastoreId"), ("HL-VM-DISK-LOCAL-ID",)),
                           (("HL-PROXMOX-CEPHFS-IMPORT", "HL-CEPHFS-HOSTS"),
                            ("HL-MAINT-STORAGE", "FourHostMaintenance::storage::storageHosts")),
                           ((*datastore, "HL-VM-DISK-POOL"), ("HL-MAINT-STORAGE",))):
        matches = [path(b["target"]) for b in inspection["bindings"] if path(b["source"]) == source]
        require(matches == [target], "Wrong VM datastore binding for " + str(source))
    selected = {}
    for field in ("className", "datastoreId", "localDatastoreId", "importDatastoreId"):
        values = inspection["parameters"]["vmDisk." + field].get("values", [])
        require(len(values) == 1 and isinstance(values[0], str) and values[0].strip(),
                "Missing VM storage selection: " + field)
        selected[field] = values[0]
    require(len({selected[k] for k in ("datastoreId", "localDatastoreId", "importDatastoreId")}) == 3,
            "VM, local and template Import datastores must be distinct in the selected product")
    return selected


def ceph_deployment(inspection, members, maintenance):
    """Follow cluster aliases through native bindings to each host's single owned service."""
    def bound(source):
        targets = [path(b["target"]) for b in inspection["bindings"] if path(b["source"]) == source]
        require(len(targets) == 1, "Missing or ambiguous Ceph binding: " + str(source))
        return targets[0]

    require(bound(("HL-MAINT-STORAGE", "PlatformProductArchitecture::CephReplicatedBlockService::configuration"))
            == ("HL-MAINT-CONFIG", "FourHostMaintenance::configuration::ceph"),
            "Four-host storage uses a different configuration")
    storage = inspection["collections"]["productStorage"]
    require(storage["ordered"], "Product storage must preserve the selected host order")
    hosts = inspection["collections"]["maintenanceRuntime"]["members"]
    runtimes = {host["id"]: host["name"] for host in hosts}
    physical = members["maintenancePhysical"]
    slots = parameter(inspection, "maintenance.ceph.storageHostIndices", True)
    osds = parameter(inspection, "maintenance.ceph.osdCountsByHost", True)
    monitors = parameter(inspection, "maintenance.ceph.monitorsByHost", True)
    managers = parameter(inspection, "maintenance.ceph.managersByHost", True)
    count = len(physical)
    require(len(storage["members"]) == parameter(inspection, "maintenance.ceph.storageHostCount")
            == len(slots) == len(osds) == len(monitors) == len(managers) == count,
            "The selected Ceph product must cover the entire host set")
    result = {}
    for member, slot, disks in zip(storage["members"], slots, osds):
        target = bound(("HL-MAINT-STORAGE", member["id"]))
        require(len(target) == 3 and target[0] == "HL-MAINT-RUNTIMES" and target[1] in runtimes
                and target[2] == "HL-PROXMOX-CEPH", "Ceph must be owned by the selected runtime")
        host = runtimes[target[1]]
        node = host.rsplit("::", 1)[-1]
        require(node not in result and 1 <= slot <= count and maintenance[host] == physical[slot - 1],
                "Ceph storage role has the wrong physical host")
        anchor = "VIEW-CEPH-" + chr(ord("A") + len(result))
        require(bound((anchor,)) == target[:2], "Ceph deployment column references a different runtime")
        result[node] = {"anchor": anchor, "server": maintenance[host], "osds": disks,
                        "monitors": monitors[slot - 1], "managerEnabled": managers[slot - 1] == 1}
    require(sum(row["managerEnabled"] for row in result.values()) == parameter(inspection, "maintenance.ceph.managerCount")
            and sum(row["monitors"] for row in result.values()) == parameter(inspection, "maintenance.ceph.monitorCount"),
            "Product placement and Ceph daemon population disagree")
    return result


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
    require(collections["cache"].get("countRefinement") == [CACHE_COUNT, SERVICE_COUNT]
            and collections["cache"]["multiplicityUpperBoundReferences"] == [CACHE_COUNT],
            "Cache membership must use the inherited VM service count")
    require(len(members["cache"]) == parameter(inspection, "cache.memberCount"),
            "Cache membership/count mismatch")
    cache_ids = [member["id"] for member in collections["cache"]["members"]]
    keyed = {item["id"]: item["name"] for item in collections["cache"]["members"]}
    require(keyed == {f"HL-PRODUCT-CACHE-{index}": f"{CACHE_REFERENCE}::'cache-{index}'"
                      for index in (1, 2)}, "Cache reference keys or IDs differ from the selected pair")
    group_ids = check_protected_groups(inspection)
    check_cache_bindings(inspection["bindings"], keyed)
    require("ProxmoxHaBehavior::KeepSeparateRule::resourceCount" in
            inspection["multiplicities"]["haResources"]["upperBoundReferences"],
            "Keep Separate rule membership must follow the selected count")
    shared = collections["cache"]["sharedFeatures"]
    require(set(inspection["guestProfile"]) == {"cache", "publication"}, "Missing managed Linux consumer")
    mode = inspection["parameters"]["cache.fullClone"]
    require(set(shared) == set(cache_ids) and mode["selected"] and len(mode["values"]) == 1
            and mode["values"][0] is True,
            "Every selected template-derived Linux guest must inherit the full-clone selection")
    count_features = {"physical": "ServerEquipmentGroup::hostCount", "runtime": "ProxmoxVirtualization::hostCount",
                      "maintenancePhysical": "ServerEquipmentGroup::hostCount",
                      "maintenanceRuntime": "ProxmoxVirtualization::hostCount",
                      "cache": "CacheService::memberCount",
                      "productStorage": "CephReplicatedBlockService::storageHostCount",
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
    maintenance_count = parameter(inspection, "maintenance.hostCount")
    require(len(members["maintenancePhysical"]) == len(members["maintenanceRuntime"]) == maintenance_count,
            "Maintenance membership/count mismatch")
    for owner, type_name in (("HL-MAINT-SERVERS", "PlatformLogicalArchitecture::ServerEquipmentGroup"),
                             ("HL-MAINT-RUNTIMES", "PlatformProductArchitecture::ProxmoxVirtualization")):
        targets = [path(b["target"]) for b in inspection["bindings"]
                   if path(b["source"]) == (owner, type_name + "::configuration")]
        require(targets == [("HL-MAINT-CONFIG",)], "Missing/ambiguous maintenance configuration binding: " + owner)
    maintenance = {member: destination(member, "maintenanceRuntime", "maintenancePhysical")
                   for member in members["maintenanceRuntime"]}
    require(set(maintenance.values()) == set(members["maintenancePhysical"]),
            "Maintenance runtimes must occupy distinct physical hosts")
    cache_hosts = {key: runtime[destination(member, "cache", "runtime")] for key, member in keyed.items()}
    require(len(set(cache_hosts.values())) == len(cache_hosts),
            "Cache members share a physical host in the selected initial placement")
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
    for host in collections["storage"]["members"]:
        service = (host["id"],)
        runtime_host = destination(host["name"], "storage", "runtime")
        runtime_id = next(item["id"] for item in collections["runtime"]["members"] if item["name"] == runtime_host)
        targets = [path(b["target"]) for b in inspection["bindings"] if path(b["source"]) == service]
        require(targets == [("HL-PRODUCT-PROXMOX", runtime_id, "HL-PROXMOX-CEPH")],
                "Storage allocation disagrees with host ownership")
        monitors = [path(b["source"]) for b in inspection["bindings"]
                    if path(b["target"]) == service + ("HL-CEPH-HOST-MON",)]
        require(len(monitors) == 1 and len(monitors[0]) == 1 and monitors[0][0] not in monitor_hosts,
                "Missing/duplicate monitor placement")
        monitor_hosts[monitors[0][0]] = storage[host["name"]]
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
    return {"status": "passed", "scope": "ThreeHostBaseline allocations, cache membership and initial host separation, manual and managed Linux reuse, FourHostMaintenance host and Ceph deployment bindings",
            "maintenanceRuntimePhysicalHosts": maintenance,
            "productCephHosts": ceph_deployment(inspection, members, maintenance),
            "vmDiskBacking": vm_disk_backing(inspection),
            "maintenanceAdmission": "not assessed",
            "manualLinuxClone": inspection["manualClone"],
            "serviceCloneExamples": inspection["serviceClones"],
            "managedLinuxReuse": inspection["guestProfile"],
            "runtimePhysicalHosts": runtime,
            "cacheMemberIds": sorted(cache_ids),
            "cacheInitialPhysicalHosts": cache_hosts,
            "platformGroupReferences": group_ids,
            "cacheSharedFeatures": {key: sorted(fields) for key, fields in shared.items()},
            "collectionSizes": {key: len(value) for key, value in sorted(members.items())},
            "observedVoterVectors": vectors, "observedStorageHostIndices": indices,
            "cacheCountRefinement": collections["cache"]["countRefinement"],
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
        request["multiplicities"] = dict(getattr(args, "multiplicity_queries", {}) or {})
        if placements:
            request["groupType"] = "ProxmoxHaBehavior::KeepSeparateRule"
            request["vmType"] = "PlatformProductArchitecture::ProxmoxVm"
            request["multiplicities"]["haResources"] = {
                "owner": "ProxmoxHaBehavior::KeepSeparateRule", "feature": "resources"}
        if part_owners:
            request["partOwners"] = sorted(part_owners)
        if "HL-OP-ACCESS" in part_owners:
            request["operationScopes"] = ["IdentityProductArchitecture::accessOperations",
                                          "CryptographicTrustProductArchitecture::issuerOperations"]
        if "HL-UNDERLAY-SWITCHED-DUAL-TYPE" in part_owners:
            request["hostVlanNetwork"] = "ProxmoxHostNetworkRealization::HostVlan::network"
        (work / "request.json").write_text(json.dumps(request, indent=2) + "\n")
        # Compile the untouched pinned adapter beside this read-only AST projection; never edit the app.
        with tempfile.TemporaryDirectory(prefix="homelab-selected-native-") as compiled:
            build = subprocess.run(["javac", "-cp", str(home / "kernel.jar"), "-d", compiled,
                                    str(adapter), str(HERE / "InspectConfiguration.java")],
                                   capture_output=True, text=True, timeout=90)
            require(build.returncode == 0, build.stdout + build.stderr)
            command = ["java", "-Xmx1g", "-Dfile.encoding=UTF-8", "-Djdk.serialFilter=!*", "-cp",
                       str(home / "kernel.jar") + os.pathsep + compiled, "InspectConfiguration", str(home / "sysml.library")]
            inspection = run_json(command, request, Path(compiled), timeout=native_timeout(300))
        (work / "inspection.json").write_text(json.dumps(inspection, indent=2) + "\n")
        if part_owners:
            summary["ownedParts"] = inspection["ownedParts"]
        if "operationScopes" in request:
            summary["sensitiveOperations"] = inspection["sensitiveOperations"]
            authority = inspection["receiptAuthority"]
            count, quorum = authority["voterCount"], authority["quorum"]
            require(len(set(authority["voters"])) == len(authority["voters"]) == count
                    and count // 2 < quorum < count,
                    "Receipt authority must retain its selected majority after a single voter loss")
            summary["receiptAuthority"] = authority
        if "hostVlanNetwork" in request:
            summary["switchedHostVlans"] = check_host_vlans(inspection)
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
