"""Screen one verified SSH or elevation decision offline. Never issue or execute a grant."""

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "shared/scripts"))
from check_operations import confirmed, fingerprint
from check_restoration import parse_json
from proxmox_capacity import Rejected, check_freshness, name, require, timestamp, valid_id


sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "shared/ansible/roles/host_elevation/files"))
from elevation_commands import COMMANDS, ROOT_SHELL


def check_proof(proof, policy, session, uid, credential, purpose, nonce, earliest, observed, now):
    """Match an independently verified passwordless ceremony to this client and session."""
    require(isinstance(proof, dict) and name(nonce) and proof["nonce"] == nonce and proof["purpose"] == purpose
            and proof["uid"] == uid and proof["credential"] == credential
            and proof["session"] == session["id"]
            and all(proof[k] == policy[k] for k in ("issuer", "client", "deviceKey", "target"))
            and confirmed(proof, "verified", "yubiKeyFido2", "pinVerified", "userPresent", "userVerified",
                          "clientBound", "credentialCurrent"), "unconfirmed-hardware-proof")
    issued = timestamp(proof["verifiedAt"])
    require(earliest <= issued <= observed <= now < timestamp(proof["expiresAt"])
            and (now - issued).total_seconds() <= policy["maxAgeSeconds"], "stale-hardware-proof")
    return issued


def assess(policy, request, evidence, now):
    """Policy belongs to the target owner. Only the exact request fields are caller-controlled."""
    require(set(request) == {"action", "login", "account", "client", "target", "jump", "session", "nonce", "argv"}
            and request["action"] in ("login", "switch", "sudo", "rootShell")
            and name(request["session"]) and name(request["nonce"]), "invalid-request")
    require(confirmed(policy, "approved", "sshAllowed") and valid_id(policy["maxAgeSeconds"])
            and all(name(policy[k]) for k in ("owner", "issuer", "client", "deviceKey", "target", "loginCredential"))
            and policy["deviceKey"] != policy["loginCredential"], "invalid-policy")
    approved, observed = timestamp(policy["approvedAt"]), timestamp(evidence["observedAt"])
    check_freshness(evidence, approved, policy["maxAgeSeconds"], as_of=now)
    require(now < timestamp(evidence["expiresAt"]) <= timestamp(policy["expiresAt"])
            and evidence["nonce"] == request["nonce"]
            and confirmed(evidence, "policyVerified", "grantsCurrent", "operationBound", "nonceConsumedOnce"),
            "unconfirmed-operation")
    uid, tier, jump = policy["uid"], policy["tier"], policy["jump"]
    require(name(uid) and re.fullmatch(r"[a-z][a-z0-9_-]{0,26}", uid)
            and uid not in {"root", "automation", "ansible", "admin", "nobody"} and not uid.endswith("_adm")
            and request["login"] == uid, "normal-login-required")
    require(type(tier) is int and tier in (0, 1, 2)
            and (jump is None if tier == 2 else name(jump) and jump not in (policy["target"], policy["client"]))
            and all(request[k] == policy[k] for k in ("client", "target", "jump")), "wrong-route")
    device, session = evidence["device"], evidence["session"]
    require(device["client"] == policy["client"] and device["key"] == policy["deviceKey"]
            and confirmed(device, "enrolled", "proofVerified"), "unverified-client")
    require(session["id"] == request["session"] and session["login"] == uid
            and type(session["tier"]) is int and session["tier"] == tier
            and all(session[k] == policy[k] for k in ("issuer", "client", "deviceKey", "target", "jump"))
            and confirmed(session, "current", "normalLoginVerified", "routeVerified", "hostKeysVerified")
            and session["forwarding"] is False, "unverified-session")
    action, nonce = request["action"], request["nonce"]
    require(action == "rootShell" or evidence.get("rootProof") is None, "unexpected-root-proof")
    require(action == "sudo" or request["argv"] == (ROOT_SHELL if action == "rootShell" else []),
            "unexpected-command")
    login_at = check_proof(evidence["loginProof"], policy, session, uid, policy["loginCredential"],
                           "login", session["loginNonce"], approved, observed, now)
    if action in ("login", "switch"):
        require(session["account"] == uid and session["switchNonce"] is None
                and session["switchVerified"] is False, "normal-session-required")
    if action == "login":
        require(request["account"] == uid and nonce == session["loginNonce"]
                and evidence["stepUp"] is None, "direct-privileged-login")
        return

    admin = policy["admin"]
    require(isinstance(admin, dict) and admin["switchAllowed"] is True
            and request["account"] == admin["uid"] == uid + "_adm"
            and name(admin["credential"]) and admin["credential"] not in (policy["deviceKey"], policy["loginCredential"]),
            "unapproved-admin-mapping")
    switch_nonce = nonce if action == "switch" else session["switchNonce"]
    if action != "switch":
        require(session["account"] == admin["uid"] and session["switchVerified"] is True
                and nonce not in (session["loginNonce"], switch_nonce), "current-admin-session-required")
    switch_at = check_proof(evidence["stepUp"], policy, session, admin["uid"], admin["credential"],
                            "switch", switch_nonce, login_at, observed, now)
    require(switch_nonce != session["loginNonce"] and switch_at > login_at, "reused-login")
    if action == "sudo":
        grants = admin["commands"]
        require(isinstance(grants, list) and all(name(k) and k in COMMANDS for k in grants)
                and any(request["argv"] == COMMANDS[k] for k in grants), "command-not-granted")
    if action == "rootShell":
        require(admin["rootShell"] is True, "root-shell-not-granted")
        root_at = check_proof(evidence.get("rootProof"), policy, session, admin["uid"], admin["credential"],
                              "rootShell", nonce, switch_at, observed, now)
        require(root_at > switch_at, "fresh-root-proof-required")


def evaluate(policy_path, request_path, evidence_path):
    paths = (policy_path, request_path, evidence_path)
    records = tuple(path.read_bytes() for path in paths)
    policy, request, evidence = map(parse_json, records)
    require(evidence["policySHA256"] == fingerprint(records[0])
            and evidence["requestSHA256"] == fingerprint(records[1]), "unbound-input")
    assess(policy, request, evidence, datetime.now(timezone.utc))
    require(records == tuple(path.read_bytes() for path in paths), "changed-input")
    return {"status": "matched", "action": request["action"], "policySHA256": evidence["policySHA256"],
            "requestSHA256": evidence["requestSHA256"], "evidenceSHA256": fingerprint(records[2]),
            "enforcement": "unassessed", "siteAcceptance": "unassessed"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for field in ("policy", "request", "evidence"):
        parser.add_argument("--" + field, type=Path, required=True)
    args = parser.parse_args()
    try:
        result = evaluate(args.policy, args.request, args.evidence)
    except Rejected as error:
        result = {"status": "withheld", "reason": str(error)}
    except (OSError, KeyError, TypeError, AttributeError, ValueError, OverflowError, RecursionError):
        result = {"status": "withheld", "reason": "missing-or-invalid-record"}
    print(json.dumps(result, sort_keys=True))
    return int(result["status"] != "matched")


if __name__ == "__main__":
    sys.exit(main())
