"""Check one reviewed Proxmox VM group's placement and HA resource affinity offline.

The caller supplies the complete group from its owning plan and binding. This checks
separation only. Cluster capacity, restart eligibility and service recovery need separate evidence.
"""

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re

from check_control_plan import Rejected, require, sha, valid_id
from proxmox_capacity import CLAIMS, check_observation, check_plan, timestamp, unique_fields


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--selection", required=True, type=Path, help="Reviewed group, plan time and digests")
    parser.add_argument("--claim", required=True, choices=CLAIMS)
    parser.add_argument("--observation", type=Path, help="Private normalized provider and HA evidence")
    parser.add_argument("--max-observation-age", type=int, help="Approved evidence lifetime in seconds")
    args = parser.parse_args(argv)
    report = {"claim": args.claim, "observation": {"status": "not-checked"}}
    stage = "plan"
    try:
        raw = args.selection.read_bytes()
        selection = json.loads(raw, object_pairs_hook=unique_fields)
        planned_at = timestamp(selection["plannedAt"])
        require(planned_at <= datetime.now(timezone.utc), "future-plan")
        plan_sha, binding_sha = selection["planSHA256"], selection["bindingSHA256"]
        require(all(isinstance(digest, str) and re.fullmatch("[0-9a-f]{64}", digest)
                    for digest in (plan_sha, binding_sha)), "invalid-selection-digest")
        members = selection["members"]
        check_plan(members, args.claim)
        report[stage] = {"status": "passed", "selectionSHA256": sha(raw), "memberCount": len(members)}
        if args.observation or args.max_observation_age is not None:
            stage = "observation"
            require(args.observation and valid_id(args.max_observation_age), "observation-needs-age-window")
            raw = args.observation.read_bytes()
            result = check_observation(json.loads(raw, object_pairs_hook=unique_fields), members, args.claim,
                                       plan_sha, binding_sha, planned_at, args.max_observation_age)
            report[stage] = {"status": "passed", "observationSHA256": sha(raw), **result}
    except Rejected as error:
        report[stage] = {"status": "failed", "reason": str(error)}
    except (OSError, ValueError, KeyError, TypeError):
        report[stage] = {"status": "failed", "reason": "missing-invalid-or-unreadable-input"}
    print(json.dumps(report, sort_keys=True))
    return int(report[stage]["status"] != "passed")


if __name__ == "__main__":
    raise SystemExit(main())
