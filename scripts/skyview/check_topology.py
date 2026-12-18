#!/usr/bin/env python3
"""Check one private host selection with the published model and pinned SysML evaluator.

The evaluator receives a Boolean and two counts. Site identities and the restoration
plan stay in the private selection. This checks topology eligibility only.
"""

import argparse
from contextlib import redirect_stdout
import io
import json
import os
from pathlib import Path
import sys
import tempfile

from selected_configurations import ROOT, assess_selected

sys.path.insert(0, str(ROOT / "shared/scripts"))
import check_capacity as capacity
from proxmox_capacity import Rejected, require, valid_id


PREDICATE = "PlatformConfiguration::TopologyAllowed"


def topology_expression(selected):
    """Derive the observed count from the distinct physical mapping, independently of approval."""
    topology = selected.get("topology")
    require(selected.get("setup") == "hosts" and isinstance(topology, dict)
            and topology.keys() == {"profile", "hostCount"} and topology["profile"] in ("ha", "maintenance")
            and valid_id(topology["hostCount"]), "expected-explicit-host-selection-without-evidence")
    hosts = capacity.approved_hosts(selected)
    maintenance = "true" if topology["profile"] == "maintenance" else "false"
    return f"{PREDICATE}({maintenance}, {topology['hostCount']}, {len(hosts)})"


def native_assessment(checks):
    # Keep concurrent publication reports separate. assess_selected retains the
    # timestamped invocation and pinned native result in its normal evidence directory.
    launcher, home, adapter = (os.environ.get(k) for k in
                               ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER"))
    require(sys.platform == "linux" and launcher and home and adapter, "missing-pinned-linux-toolchain")
    with tempfile.TemporaryDirectory(prefix="homelab-topology-") as work, redirect_stdout(io.StringIO()):
        args = argparse.Namespace(skyview=launcher, toolchain=home, adapter=adapter,
                                  report=Path(work) / "assessment.json", native_checks=checks)
        return assess_selected(args)


def check_topology(source, destination):
    require(source.resolve() != destination.resolve(), "unsafe-output-path")
    raw = source.read_bytes()
    selected = capacity.parse_json(raw)
    expression = topology_expression(selected)
    try:
        baseline = capacity.model()
    except ValueError:
        raise Rejected("missing-or-stale-native-publication") from None
    capacity.check_selection(selected, baseline, require_native=False)
    assessment = native_assessment({"siteTopology": expression})
    outcome = assessment.get("nativeOutcomes", {}).get("siteTopology")
    require(outcome is not False, "native-topology-rejected")
    require(outcome is True and assessment["status"] == "passed"
            and assessment.get("allMaterialToolInputsUnchanged") is True
            and assessment.get("modelSourcesSHA256") == selected["modelSourcesSHA256"],
            "native-assessment-incomplete-or-stale")
    selected["topology"]["native"] = {
        "predicate": PREDICATE, "passed": True, "inputSHA256": capacity.topology_digest(selected),
    }
    capacity.check_selection(selected, baseline)
    require(source.read_bytes() == raw, "selection-changed-during-assessment")
    capacity.write_private(destination, selected, source)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--selection", required=True, type=Path, help="Private hosts selection before assessment")
    parser.add_argument("--output", required=True, type=Path, help="Separate private selection with native evidence")
    args = parser.parse_args(argv)
    try:
        check_topology(args.selection, args.output)
    except Rejected as error:
        print(json.dumps({"status": "failed", "reason": str(error)}))
        return 1
    except (OSError, ValueError, TypeError, KeyError, AttributeError, RuntimeError):
        print(json.dumps({"status": "failed", "reason": "invalid-selection-publication-or-toolchain"}))
        return 1
    print(json.dumps({"status": "passed", "scope": "host-topology-eligibility"}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
