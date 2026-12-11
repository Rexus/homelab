"""Validate the native project, publish real SkyView SVGs, and prepare a reviewable ZIP."""

import argparse
import hashlib
from io import BytesIO
import json
import os
import stat
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo
from check_configurations import assess_selected

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
MODELS = ROOT / "architecture/models"
RENDER_SOURCE = MODELS / "HomelabLogicalArchitecture.sysml"
PLACEMENT_SOURCE = MODELS / "views/HomelabPlacementViews.sysml"
CONFIGURATION_SOURCE = MODELS / "platform/PlatformConfiguration.sysml"
OUTPUT = ROOT / "architecture/generated"
WORK = ROOT / ".tmp/skyview"
CONFIG = HERE / "Homelab.views.json"
PLACEMENT_CONFIG = HERE / "HomelabPlacement.views.json"
CONFIGURATION_CONFIG = HERE / "HomelabConfiguration.views.json"
INTAKE_SOURCE = MODELS / "software-intake/SoftwareIntakeProductArchitecture.sysml"
INTAKE_CONFIG = HERE / "SoftwareIntakeProxyPair.views.json"
INTAKE_LOGICAL_SOURCE = MODELS / "software-intake/SoftwareIntakeLogicalArchitecture.sysml"
INTAKE_LOGICAL_CONFIG = HERE / "SoftwareIntakeLogicalView.views.json"
LOCK = HERE / "toolchain.lock.json"
PROVENANCE = ROOT / "third-party/sysmod/source.json"
NAMES = {"system-context": "HomelabSystemContext.svg", "system-overall": "HomelabSystemOverall.svg",
         "three-host-placement": "HomelabThreeHostPlacement.svg",
         "configuration-design": "HomelabConfigurationDesign.svg",
         "controlled-proxy-pair": "software-intake/SoftwareIntakeControlledProxyPair.svg",
         "software-intake-logical": "software-intake/SoftwareIntakeLogicalView.svg",
         "hsm-client-path": "trust/HomelabHsmAccess.svg",
         "usb-hsm-internals": "trust/HomelabUsbHsm.svg",
         "offline-ca-ceremony": "trust/HomelabOfflineCertificateAuthority.svg",
         "runtime-service-trust": "service-access/HomelabRuntimeTrust.svg",
         "shared-platform-providers": "platform/SharedPlatformProviders.svg",
         "delegated-provisioning": "platform/DelegatedProvisioning.svg",
         "control-write-coverage": "resilience/HomelabControlWriteCoverage.svg",
         "protected-evidence-receipt": "trust-and-evidence/HomelabProtectedEvidenceReceipt.svg",
         "logging-and-telemetry": "trust-and-evidence/HomelabLoggingAndTelemetry.svg",
         "verified-software-publication": "software-intake/VerifiedSoftwarePublication.svg",
         "approved-artifact-delivery": "software-delivery/ApprovedArtifactDelivery.svg",
         "identity-reference-deployment": "control-services/IdentityReferenceDeployment.svg",
         "private-kubernetes-api-endpoint": "platform/HomelabPrivateApiEndpoint.svg",
         "published-service-reference": "service-access/PublicEdgeReference.svg",
         "lab-application-access": "service-access/PrivateLabApplication.svg",
         "public-certificate-distribution": "service-access/PublicCertificateDistribution.svg",
         "delivery-flux-authority": "software-delivery/TierOneDeliveryAuthority.svg",
         "delivery-gitlab-runtime": "software-delivery/GitLabReferencePlacement.svg",
         "delivery-ci-execution": "software-delivery/BuildExecutionBoundaries.svg",
         "delivery-spinnaker-recovery": "software-delivery/SpinnakerRuntimeAndRecovery.svg",
         "delivery-harbor-runtime": "software-delivery/HarborRegistryReference.svg",
         "delivery-boot-image-publication": "software-delivery/BootImagePublication.svg",
         "observability-signal-paths": "trust-and-evidence/ObservabilitySignalPaths.svg",
         "observability-reader-paths": "trust-and-evidence/ObservabilityReaderPaths.svg",
         "observability-workload-export": "trust-and-evidence/ObservabilityWorkloadExport.svg",
         "independent-health-runtime": "trust-and-evidence/IndependentHealthRuntime.svg",
         "protected-logging-reference-path": "trust-and-evidence/ProtectedLoggingReferencePath.svg",
         "authorized-recovery-path": "resilience/AuthorizedRecoveryPath.svg",
         "control-application-reference": "control-services/ControlApplicationReference.svg",
         "observability-approved-side-paths": "trust-and-evidence/ObservabilityApprovedSidePaths.svg"}
VIEW_INPUTS = {"system-context": (RENDER_SOURCE, CONFIG), "system-overall": (RENDER_SOURCE, CONFIG),
               "three-host-placement": (PLACEMENT_SOURCE, PLACEMENT_CONFIG),
               "configuration-design": (CONFIGURATION_SOURCE, CONFIGURATION_CONFIG),
               "controlled-proxy-pair": (INTAKE_SOURCE, INTAKE_CONFIG),
               "software-intake-logical": (INTAKE_LOGICAL_SOURCE, INTAKE_LOGICAL_CONFIG),
               "hsm-client-path": (MODELS / "trust/HomelabHsmAccess.sysml", HERE / "HomelabHsmAccess.views.json"),
               "usb-hsm-internals": (MODELS / "trust/HomelabUsbHsm.sysml", HERE / "HomelabUsbHsm.views.json"),
               "offline-ca-ceremony": (MODELS / "trust/HomelabOfflineCertificateAuthority.sysml",
                                       HERE / "HomelabOfflineCertificateAuthority.views.json"),
               "runtime-service-trust": (MODELS / "service-access/HomelabRuntimeTrust.sysml",
                                         HERE / "HomelabRuntimeTrust.views.json"),
               "shared-platform-providers": (MODELS / "platform/PlatformLogicalArchitecture.sysml",
                                              HERE / "PlatformProviderViews.views.json"),
               "delegated-provisioning": (MODELS / "platform/PlatformLogicalArchitecture.sysml",
                                           HERE / "PlatformProviderViews.views.json"),
               "control-write-coverage": (MODELS / "resilience/HomelabControlWriteCoverage.sysml",
                                           HERE / "HomelabControlWriteCoverage.views.json"),
               "protected-evidence-receipt": (MODELS / "trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml",
                                               HERE / "HomelabProtectedEvidenceReceipt.views.json"),
               "logging-and-telemetry": (MODELS / "HomelabCapabilityArchitecture.sysml",
                                          HERE / "HomelabLoggingAndTelemetry.views.json"),
               "verified-software-publication": (MODELS / "software-intake/SoftwareIntakeProductArchitecture.sysml",
                                                  HERE / "SoftwareIntakeProxyPair.views.json"),
               "approved-artifact-delivery": (MODELS / "software-delivery/HomelabArtifactSupply.sysml",
                                               HERE / "ApprovedArtifactDelivery.views.json"),
               "identity-reference-deployment": (MODELS / "control-services/IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "private-kubernetes-api-endpoint": (MODELS / "platform/HomelabPrivateApiEndpoint.sysml",
                   HERE / "HomelabPrivateApiEndpoint.views.json"),
               "published-service-reference": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "lab-application-access": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "public-certificate-distribution": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "delivery-flux-authority": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-gitlab-runtime": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-ci-execution": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-spinnaker-recovery": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-harbor-runtime": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-boot-image-publication": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "observability-signal-paths": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "observability-reader-paths": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "observability-workload-export": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "independent-health-runtime": (MODELS / "trust-and-evidence/IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "protected-logging-reference-path": (MODELS / "trust-and-evidence/IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "authorized-recovery-path": (MODELS / "resilience/RecoveryAccessArchitecture.sysml",
                   HERE / "RecoveryAccessArchitecture.views.json"),
               "control-application-reference": (MODELS / "control-services/ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "observability-approved-side-paths": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json")}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def normalized(path):
    # Git CRLF conversion must not change semantic-source or export fingerprints.
    return path.read_text(encoding="utf-8-sig").replace("\r\n", "\n").encode("utf-8")


def encoded(value):
    return (json.dumps(value, indent=2, ensure_ascii=False) + "\n").encode("utf-8")


def native_sources():
    return sorted([*MODELS.rglob("*.sysml"), *MODELS.rglob("*.kerml")],
                  key=lambda p: p.relative_to(MODELS).as_posix())


def verify_membership(svg, view):
    tree = ET.fromstring(svg)
    for attribute, selected in (
        ("data-model", {n["element"] for n in view["nodes"]}),
        ("data-relation", {e["element"] for e in view["edges"]}),
        ("data-boundary", {b["id"] for b in view.get("boundaries", [])}),
    ):
        actual = {element.attrib[attribute] for element in tree.iter() if attribute in element.attrib}
        if actual != selected:
            raise RuntimeError(f"SVG {attribute} membership differs from selection for {view['id']}")
    if tree.attrib.get("data-view-id") != view["id"]:
        raise RuntimeError("SVG view identity differs from selection")


def verify_dependency_sources():
    record = json.loads(PROVENANCE.read_text(encoding="utf-8"))
    hashes = {PROVENANCE.relative_to(ROOT).as_posix(): sha(normalized(PROVENANCE))}

    def visit(value):
        if isinstance(value, dict):
            if "localPath" in value and "sha256" in value:
                path = (ROOT / value["localPath"]).resolve()
                if not path.is_relative_to(ROOT) or sha(path.read_bytes()) != value["sha256"]:
                    raise RuntimeError(f"Vendored dependency differs from provenance: {value['localPath']}")
                hashes[value["localPath"]] = value["sha256"]
            for child in value.values():
                visit(child)
        elif isinstance(value, list):
            for child in value:
                visit(child)

    visit(record)
    if len(hashes) < 3:
        raise RuntimeError("SYSMOD provenance must pin at least its native source and license")
    return hashes


def invoke(command):
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=360)
    if result.returncode:
        raise RuntimeError(result.stdout + result.stderr)
    return result.stdout


def validate(binary, toolchain, lock, source_bytes):
    identity = json.loads(invoke([binary, "version", "-json"]))
    for key in ("revision", "sourceState", "executableSHA256"):
        if identity.get(key) != lock["skyview"][key]:
            raise RuntimeError(f"SkyView {key} differs from toolchain.lock.json")
    options = ["-toolchain", toolchain] if toolchain else []
    standards = json.loads(invoke([binary, "standards-info", *options]))
    if standards.get("state") != "verified":
        raise RuntimeError("Native standards installation is not verified")
    if standards.get("lockSHA256") != lock["standardsLockSHA256"]:
        raise RuntimeError("Native standards lock differs from toolchain.lock.json")
    report = WORK / "native-validation.json"
    # Never reuse an earlier passing report; the checker writes failed attempts too.
    report.unlink(missing_ok=True)
    # Keep temporary validator I/O on Linux storage; source authority stays in this checkout.
    # A WSL-mounted Windows working directory can exhaust the native check's time budget.
    with tempfile.TemporaryDirectory(prefix="homelab-native-validation-") as temporary:
        native_root = Path(temporary)
        for source, data in source_bytes.items():
            target = native_root / source.relative_to(MODELS)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        result = subprocess.run(
            [binary, "lint", "-project-dir", str(native_root), *options, "-timeout", "10m",
             "-report", str(report)], cwd=native_root, capture_output=True, text=True, timeout=660,
        )
    (WORK / "native-validation.log").write_text(result.stdout + result.stderr, encoding="utf-8")
    if result.returncode or not report.exists():
        raise RuntimeError(f"Native validation failed or unavailable; inspect {report}")
    checked = json.loads(report.read_text(encoding="utf-8"))
    if checked.get("status") != "passed":
        raise RuntimeError(f"Native validation status is {checked.get('status')}; inspect {report}")
    return identity, standards, checked


def bundle_inputs(source_bytes):
    # Stream baseline blobs through Git and read only changed tracked files on the
    # working-tree filesystem. Native inputs and rendered outputs have their own gates.
    generated = {(OUTPUT / output).relative_to(ROOT).as_posix()
                 for output in (*NAMES.values(), "manifest.json")}

    def include(relative):
        return Path(relative).suffix.lower() not in {".sysml", ".kerml"} and relative not in generated

    git = os.environ.get("HOMELAB_BUNDLE_GIT", "git")
    baseline = subprocess.check_output([git, "archive", "--format=zip", "HEAD"], cwd=ROOT, timeout=120)
    with ZipFile(BytesIO(baseline)) as snapshot:
        files = {item.filename: snapshot.read(item) for item in snapshot.infolist()
                 if not item.is_dir() and not stat.S_ISLNK(item.external_attr >> 16)
                 and include(item.filename)}

    changed = subprocess.check_output(
        [git, "diff", "--name-only", "--no-renames", "-z", "HEAD", "--"], cwd=ROOT, timeout=120,
    )
    for entry in changed.split(b"\0"):
        if not entry:
            continue
        relative = os.fsdecode(entry)
        if not include(relative):
            continue
        path = ROOT / relative
        if path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(ROOT):
            files[relative] = path.read_bytes()
        else:
            files.pop(relative, None)

    manifest = {"version": 1, "name": "Homelab architecture",
                "origin": {"kind": "upload"},
                "defaultView": {"file": RENDER_SOURCE.relative_to(ROOT).as_posix(), "id": "system-overall"}}
    files[".skyview.project.json"] = encoded(manifest)
    files.update({p.relative_to(ROOT).as_posix(): data for p, data in source_bytes.items()})
    for source, layout in dict(VIEW_INPUTS.values()).items():
        sidecar = source.with_name(f".{source.stem}.views.json")
        selection = normalized(layout)
        files[layout.relative_to(ROOT).as_posix()] = selection
        files[sidecar.relative_to(ROOT).as_posix()] = selection
    return files


def prepare_bundle(files):
    bundle_path = WORK / "Homelab.skyview.zip"
    with ZipFile(bundle_path, "w") as bundle:
        for name, data in sorted(files.items()):
            entry = ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            entry.compress_type = ZIP_DEFLATED
            bundle.writestr(entry, data)
    return bundle_path


def publish(args):
    if sys.platform != "linux":
        raise RuntimeError("Run this workflow in Linux (the existing AlmaLinux WSL environment)")
    if not args.skyview:
        raise RuntimeError("Set SKYVIEW_BIN or pass --skyview with the pinned Linux executable")
    WORK.mkdir(parents=True, exist_ok=True)
    lock = json.loads(LOCK.read_text(encoding="utf-8"))
    dependency_hashes = verify_dependency_sources()
    sources = native_sources()
    if not sources or not (MODELS / "HomelabProject.sysml").is_file():
        raise RuntimeError("Expected the native HomelabProject.sysml entry point and project sources")
    source_bytes = {p: normalized(p) for p in sources}
    source_snapshot = {p.relative_to(ROOT).as_posix(): sha(data) for p, data in source_bytes.items()}
    layouts = tuple(dict.fromkeys(layout for _, layout in VIEW_INPUTS.values()))
    presentation_paths = (*layouts, LOCK, Path(__file__),
                          HERE / "check_configurations.py", HERE / "selected_configurations.py",
                          HERE / "InspectConfiguration.java")
    presentation_snapshot = {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in presentation_paths}
    identity, standards, checked = validate(args.skyview, args.toolchain, lock, source_bytes)
    current_sources = native_sources()
    if source_snapshot != {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in current_sources}:
        raise RuntimeError("Native sources changed during validation; rerun against the new baseline")
    if dependency_hashes != verify_dependency_sources():
        raise RuntimeError("Dependency provenance changed during validation; rerun")
    if checked.get("filesChecked") != len(sources):
        raise RuntimeError("Native validator source scope differs from the publication source scope")
    # Static validity does not execute selected-value constraints or establish placement.
    # Read the selected native model with the pinned evaluator, independently of literal examples.
    configuration_assessment = assess_selected(args)
    if configuration_assessment.get("status") != "passed":
        raise RuntimeError("Selected native configuration assessment failed or was unavailable; inspect .tmp/skyview/selected-configuration.json")
    if source_snapshot != {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in native_sources()}:
        raise RuntimeError("Native sources changed during configuration assessment; rerun")
    bundle_files = bundle_inputs(source_bytes)
    # Each saved view selects declarations in its owning source. The placement context
    # binds typed references to existing occurrences; it is not another operational model.
    views = [view for layout in layouts for view in json.loads(layout.read_text(encoding="utf-8"))["views"]]
    if len(views) != len(NAMES) or {v["id"] for v in views} != set(NAMES) or set(NAMES) != set(VIEW_INPUTS):
        raise RuntimeError("Saved view IDs do not match the publication registry")
    outputs = {}
    for view in views:
        native, config = VIEW_INPUTS[view["id"]]
        destination = WORK / NAMES[view["id"]]
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.unlink(missing_ok=True)
        invoke([args.skyview, "render", "-in", str(native), "-views", str(config),
                "-view", view["id"], "-out", str(destination)])
        outputs[NAMES[view["id"]]] = destination.read_bytes()
        verify_membership(outputs[NAMES[view["id"]]], view)
    if source_bytes != {p: normalized(p) for p in native_sources()}:
        raise RuntimeError("Native sources changed during rendering; no publication written")
    if presentation_snapshot != {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in presentation_paths}:
        raise RuntimeError("Presentation or tooling changed during publication; no publication written")
    if dependency_hashes != verify_dependency_sources() or bundle_files != bundle_inputs(source_bytes):
        raise RuntimeError("Dependency or bundle input changed during publication; no publication written")
    if json.loads(invoke([args.skyview, "version", "-json"])) != identity:
        raise RuntimeError("Renderer executable changed during publication; no publication written")
    manifest = {
        "version": 1,
        "scope": "Model-derived design-intent views; no implementation or operational verdict",
        "baseline": lock["deploymentBaseline"],
        "sources": source_snapshot,
        "renderInput": {"path": RENDER_SOURCE.relative_to(ROOT).as_posix(),
                        "sha256": source_snapshot[RENDER_SOURCE.relative_to(ROOT).as_posix()]},
        "dependencyProvenance": dependency_hashes,
        "presentation": presentation_snapshot,
        "skyview": {k: identity[k] for k in ("version", "revision", "sourceState", "executableSHA256")},
        "nativeValidation": {
            "status": checked["status"], "filesChecked": checked.get("filesChecked"),
            "sourceSHA256": checked.get("sourceSHA256"),
            "standardsRelease": standards["release"]["release"],
            "lockSHA256": standards["lockSHA256"],
            "adapterSHA256": standards.get("adapterSHA256"),
            "libraryFindings": len(checked.get("libraryDiagnostics", [])),
            "projectFindings": len(checked.get("diagnostics", [])),
            "meaning": "Native static project validation; not standards conformance certification",
        },
        "configurationAssessment": configuration_assessment,
        "views": [{"id": v["id"], "subject": v["subject"], "output": NAMES[v["id"]],
                   "renderInput": {"path": VIEW_INPUTS[v["id"]][0].relative_to(ROOT).as_posix(),
                                   "sha256": source_snapshot[VIEW_INPUTS[v["id"]][0].relative_to(ROOT).as_posix()]},
                   "selection": VIEW_INPUTS[v["id"]][1].relative_to(ROOT).as_posix(),
                   "sha256": sha(outputs[NAMES[v["id"]]])} for v in views],
    }
    outputs["manifest.json"] = encoded(manifest)
    if args.check:
        stale = [name for name, data in outputs.items()
                 if not (OUTPUT / name).is_file() or (OUTPUT / name).read_bytes() != data]
        if stale:
            raise RuntimeError("Generated outputs are missing or stale: " + ", ".join(stale))
        print("PASS: native project validation and all generated views/manifest are current")
    else:
        for name, data in outputs.items():
            published = OUTPUT / name
            published.parent.mkdir(parents=True, exist_ok=True)
            published.write_bytes(data)
        print(f"Published {len(views)} SkyView SVGs and their source/tool manifest")
    bundle_files.update({(OUTPUT / name).relative_to(ROOT).as_posix(): data
                         for name, data in outputs.items()})
    bundle = prepare_bundle(bundle_files)
    print(f"Importable project ZIP: {bundle}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", nargs="?", choices=["publish"], default="publish")
    parser.add_argument("--skyview", default=os.environ.get("SKYVIEW_BIN"))
    parser.add_argument("--toolchain", default=os.environ.get("SKYVIEW_SYSML_HOME"))
    parser.add_argument("--adapter", default=os.environ.get("SKYVIEW_NATIVE_ADAPTER"),
                        help="Exact pinned native evaluator adapter source")
    parser.add_argument("--check", action="store_true", help="validate and reject stale published output")
    args = parser.parse_args()
    try:
        publish(args)
    except (RuntimeError, subprocess.TimeoutExpired, OSError, ValueError, KeyError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
