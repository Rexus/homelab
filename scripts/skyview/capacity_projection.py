"""Project verified topology floors, default host count, loss budget and native source identity."""

from pathlib import Path

from check_control_plan import checked_selection, require, sha, valid_id
from check_restoration import read_json
from proxmox_capacity import host_slots
from selected_configurations import obligations, snapshot
from workflow import NATIVE_PROBES, normalized


def _checked_publication(upstream, manifest):
    def published_hash(relative):
        digest = sha(normalized(upstream / relative))
        require(manifest["presentation"][relative] == digest, f"stale-publication-input:{relative}")
        return digest

    lock_file = "scripts/skyview/toolchain.lock.json"
    published_hash(lock_file)
    lock = read_json(upstream / lock_file)
    sources = {path: sha(text.encode()) for path, text in snapshot(upstream / "architecture/model").items()}
    require("configurationAssessment" in manifest, "missing-published-configuration")
    selection = checked_selection(manifest, sources, lock)
    native = manifest["nativeValidation"]
    require(native["filesChecked"] == len(sources) and manifest["sources"] == {
        "architecture/model/" + path: digest for path, digest in sources.items()
    }, "native-publication-source-mismatch")
    require(native["lockSHA256"] == lock["standardsLockSHA256"]
            and native["adapterSHA256"] == selection["adapterSHA256"]
            and all(manifest["skyview"][key] == lock["skyview"][key]
                    for key in ("revision", "sourceState", "executableSHA256")), "native-publication-pin-mismatch")
    for filename, field in (("selected_configurations.py", "driverSHA256"),
                            ("InspectConfiguration.java", "inspectionHelperSHA256"),
                            ("check_configurations.py", "entrypointSHA256")):
        require(published_hash("scripts/skyview/" + filename) == selection[field], "native-assessment-tool-stale")
    for key in ("platformLifecycleAssessment", "platformGuestHandoffAssessment", "proxmoxHaAssessment",
                "availabilityAssessment", "vmPairSpreadAssessment", "hostMaintenanceAssessment",
                "storageQualificationAssessment", "hardwareInventoryAssessment",
                "hardwareSizingAssessment", "combinedCapacityAssessment",
                "protectedCapacityAssessment",
                "restorationMilestoneAssessment"):
        fixture, cases, _ = NATIVE_PROBES[key]
        result = manifest[key]
        require(result["status"] == "passed" and result["casesChecked"] == cases
                and result["fixtureSHA256"] == published_hash(f"tests/fixtures/{fixture}.sysml"),
                f"native-probe-incomplete:{key}")
    return selection


def checked_host_topologies(selection):
    """Resolve both published host maps after checking the selected native obligations."""
    parameters = selection["selectedParameters"]
    fields = {key: {"selected": values is not None} for key, values in parameters.items()}
    expected, pending = obligations({"parameters": fields}, selection["selectedConfiguration"])
    outcomes = selection["nativeOutcomes"]
    require(pending == selection["unselectedFields"] and outcomes.keys() == expected.keys()
            and all(value is True for value in outcomes.values()), "native-capacity-obligations-not-passed")
    hosts, = parameters["hostCount"]
    budget, = parameters["oneHostFailureBudget"]
    placement = selection["placementConsistency"]
    sizes = placement["collectionSizes"]
    require(valid_id(hosts) and valid_id(budget) and budget == 1 and hosts > budget
            and selection["declaredHostCountBindings"]["status"] == placement["status"] == "passed"
            and sizes["physical"] == sizes["runtime"] == hosts, "unchecked-host-population")
    maintenance, = parameters["maintenance.hostCount"]
    require(valid_id(maintenance) and maintenance == hosts + budget
            and sizes["maintenancePhysical"] == sizes["maintenanceRuntime"] == maintenance,
            "unchecked-maintenance-population")

    def slots(field, count):
        rows = [{"nodeName": runtime.rsplit("::", 1)[-1], "physicalHostId": server.rsplit("::", 1)[-1]}
                for runtime, server in sorted(placement[field].items())]
        return host_slots({"hosts": rows}, count)

    return {"ha": slots("runtimePhysicalHosts", hosts),
            "maintenance": slots("maintenanceRuntimePhysicalHosts", maintenance)}, budget


def published_model(upstream: Path):
    """Refuse an incomplete or stale publication before generating or using a site binding."""
    try:
        manifest = read_json(upstream / "architecture/generated/manifest.json")
        selection = _checked_publication(upstream, manifest)
        sites, budget = checked_host_topologies(selection)
        storage = selection["placementConsistency"]["vmDiskBacking"]
        for field in ("className", "datastoreId", "localDatastoreId", "importDatastoreId"):
            require(isinstance(storage[field], str) and storage[field].strip()
                    and selection["selectedParameters"]["vmDisk." + field] == [storage[field]],
                    "unchecked-vm-storage-selection")
        return {"modelSourcesSHA256": selection["modelSourcesSHA256"],
                "cephGuestDatastore": {"datastoreId": storage["datastoreId"]},
                "hostCount": len(sites["ha"]), "oneHostFailureBudget": budget,
                "topologyMinimums": {profile: len(slots) for profile, slots in sites.items()}}
    except (OSError, KeyError, TypeError, ValueError, AttributeError) as error:
        raise ValueError(f"Republish the native model before using shared capacity checks ({error})") from None
