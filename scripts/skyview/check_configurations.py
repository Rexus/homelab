"""Assess selected native configurations and separate native predicate examples.

JSON supplies test data and expected outcomes only. SysML owns every formula.
Each case starts a fresh official evaluator process; no alternate source parser,
arithmetic implementation, copied predicate or live project update is used.
Complete-project native validation remains a separate publication gate.
"""
import argparse
import concurrent.futures
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

from selected_configurations import MODEL_ROOT, assess_selected, snapshot

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def literal(value):
    """Serialize literal test arguments, never interpret model expressions."""
    if isinstance(value, list):
        require(bool(value), "Test sequences must be nonempty")
        return "(" + ", ".join(literal(item) for item in value) + ")"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    raise RuntimeError("Cases accept integer/Boolean literals and nonempty sequences only")


def run_json(command):
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=60)
    require(result.returncode == 0, result.stdout + result.stderr)
    return json.loads(result.stdout)


def check(args):
    require(sys.platform == "linux", "Run the native checks in Linux (existing AlmaLinux WSL)")
    require(args.skyview and args.toolchain and args.adapter,
            "Set SKYVIEW_BIN, SKYVIEW_SYSML_HOME and SKYVIEW_NATIVE_ADAPTER, or pass their flags")
    require(args.jobs in (1, 2), "Use one or two independent native processes")
    lock = json.loads((HERE / "toolchain.lock.json").read_bytes())
    tool = run_json([args.skyview, "version", "-json"])
    require(all(tool.get(key) == lock["skyview"][key] for key in ("revision", "sourceState", "executableSHA256")),
            "SkyView evaluator launcher differs from the publication pin")
    standards = run_json([args.skyview, "standards-info", "-toolchain", args.toolchain])
    require(standards.get("state") == "verified" and standards["lockSHA256"] == lock["standardsLockSHA256"],
            "Native standards installation differs from its verified publication pin")
    adapter = Path(args.adapter).resolve()
    require(sha(adapter.read_bytes()) == standards["adapterSHA256"], "Native adapter source differs from the pinned adapter")
    case_bytes = Path(args.cases).read_bytes()
    specification = json.loads(case_bytes)
    require(specification["version"] == 1 and specification["cases"], "Expected versioned nonempty test cases")
    source = (ROOT / specification["source"]).resolve()
    require(source.is_relative_to(MODEL_ROOT.resolve()),
            f"Policy source must be in {MODEL_ROOT.relative_to(ROOT).as_posix()}")
    # Policy calls HA behavior and references protection requirements from other owners.
    # Use the same complete native input as selection assessment, including indirect imports.
    files = snapshot(MODEL_ROOT)
    policy = source.relative_to(MODEL_ROOT.resolve()).as_posix()
    require(policy in files, "The configuration policy must be a native source")
    require("ParameterCheck.sysml" not in files, "Reserved example source already exists")
    hashes = {path: sha(text.encode("utf-8")) for path, text in files.items()}
    policy_hash = hashes[policy]
    driver_hash = sha(Path(__file__).read_bytes())
    cases = specification["cases"]
    require(len({case["id"] for case in cases}) == len(cases), "Case identities must be unique")
    for case in cases:
        require(case["id"] and all(c.isalnum() or c in "-_" for c in case["id"]), "Invalid case identity")
        require(type(case["expected"]) is bool and isinstance(case["arguments"], list), "Expected Boolean outcomes and argument lists")
        require(all(part.isidentifier() for part in case["calculation"].split("::")), "Use simple qualified calculation names")
        for value in case["arguments"]:
            literal(value)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    work = ROOT / ".tmp/skyview/configuration-checks" / stamp
    work.mkdir(parents=True, exist_ok=False)
    home = Path(args.toolchain).resolve()
    command = ["java", "-Xmx1g", "-Dfile.encoding=UTF-8", "-Djdk.serialFilter=!*", "-cp",
               str(home / "kernel.jar"), str(adapter), str(home / "sysml.library")]

    def evaluate(case):
        directory = work / case["id"]
        directory.mkdir()
        invocation = "package ConfigurationParameterCheck { calc def SelectedCase { return : ScalarValues::Boolean = " \
            + case["calculation"] + "(" + ", ".join(literal(v) for v in case["arguments"]) + "); } }"
        request = {"files": {**files, "ParameterCheck.sysml": invocation},
                   "calculation": {"file": "ParameterCheck.sysml", "name": "ConfigurationParameterCheck::SelectedCase", "arguments": []}}
        record = {**case, "generatedInvocation": invocation, "passed": False}
        try:
            # A fresh process prevents cross-case native execution state from becoming evidence.
            result = subprocess.run(command, input=json.dumps(request), text=True, capture_output=True,
                                    cwd=directory, timeout=600)
            (directory / "stdout.json").write_text(result.stdout, encoding="utf-8")
            (directory / "stderr.log").write_text(result.stderr, encoding="utf-8")
            response = json.loads(result.stdout) if result.stdout else None
            record.update({"returncode": result.returncode, "nativeResult": response,
                           "passed": result.returncode == 0 and response is not None
                           and response.get("filesChecked") == len(files) + 1
                           and response.get("value") is case["expected"] and not response.get("diagnostics")
                           and not response.get("evaluationError")})
        except (OSError, ValueError, subprocess.TimeoutExpired) as error:
            record["error"] = str(error)
        (directory / "report.json").write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
        print(f"{'PASS' if record['passed'] else 'FAIL'}: {case['id']}", flush=True)
        return record

    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        results = list(pool.map(evaluate, cases))
    unchanged = files == snapshot(MODEL_ROOT)
    report = {"version": 1, "scope": specification["scope"], "policySource": source.relative_to(ROOT).as_posix(),
              "policySourceSHA256": policy_hash, "caseInputsSHA256": sha(case_bytes), "sources": hashes,
              "testDriverSHA256": driver_hash,
              "sourceUnchangedDuringChecks": unchanged, "freshNativeProcessPerCase": True,
              "skyview": tool, "standardsRelease": standards["release"]["release"],
              "standardsLockSHA256": standards["lockSHA256"], "adapterSHA256": standards["adapterSHA256"],
              "cases": results, "status": "passed" if unchanged and all(item["passed"] for item in results) else "failed"}
    destination = work / "report.json"
    destination.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"{report['status'].upper()}: {len(results)} native parameter examples; report: {destination}")
    return 0 if report["status"] == "passed" else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skyview", default=os.environ.get("SKYVIEW_BIN"))
    parser.add_argument("--toolchain", default=os.environ.get("SKYVIEW_SYSML_HOME"))
    parser.add_argument("--adapter", default=os.environ.get("SKYVIEW_NATIVE_ADAPTER"), help="Exact pinned SkyViewValidator.java source")
    parser.add_argument("--cases", default=str(HERE / "configuration-cases.json"))
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--mode", choices=("selected", "examples", "all"), default="all",
                        help="Selected native bindings/placements and literal predicate regressions are separate gates")
    parser.add_argument("--models", type=Path, help="Native project copy for isolated assessment controls")
    parser.add_argument("--report", type=Path, help="Selected-assessment report (timestamps stay outside its deterministic summary)")
    parser.add_argument("--configuration", help="Qualified native parameter selection; default ThreeHostBaseline::configuration")
    parser.add_argument("--predicates-only", action="store_true", help="Explicit analytical profile screening; no population/placement qualification")
    args = parser.parse_args()
    try:
        selected = assess_selected(args) if args.mode in ("selected", "all") else None
        if selected is not None and selected["status"] != "passed":
            raise SystemExit(1)
        raise SystemExit(check(args) if args.mode in ("examples", "all") else 0)
    except (RuntimeError, OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        print("FAIL: " + str(error), file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
