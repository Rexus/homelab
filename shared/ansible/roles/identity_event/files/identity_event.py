#!/usr/bin/python3 -ISB
"""Publish a minimal decision marker to this producer's native system journal."""
import json
import os
import re
import secrets
import socket
import sys
import time


EVENTS = {
    ("ssh-issuer", "challenge"): ("pending", "refused"),
    ("ssh-issuer", "complete"): ("enrolled", "issued", "refused"),
    ("ssh-issuer", "withdraw"): ("withdrawn", "refused"),
    ("admin-approval", "begin"): ("pending", "refused"),
    ("admin-approval", "complete"): ("approved", "refused"),
    ("admin-approval", "retire"): ("retired", "refused"),
    ("target-authorization", "accept"): ("ready", "assessed-only", "refused"),
    ("target-authorization", "switch"): ("authorized", "refused"),
    ("target-authorization", "sudo"): ("authorized", "refused"),
    ("keycloak-withdrawal", "apply"): ("verified", "unverified"),
    ("session-termination", "terminate"): ("closed", "stale", "unconfirmed"),
    ("session-termination", "check"): ("closed", "stale", "unconfirmed"),
    ("workstation-fido2", "enroll"): ("staged", "refused"),
    ("workstation-fido2", "withdraw"): ("staged", "refused"),
}
JOURNAL = "/run/systemd/journal/socket"


def validate_event(event):
    return (isinstance(event, dict)
            and set(event) == {"owner", "operation", "decision", "eventId", "at"}
            and all(isinstance(event[field], str) for field in ("owner", "operation", "decision", "eventId"))
            and event["decision"] in EVENTS.get((event["owner"], event["operation"]), ())
            and re.fullmatch("[a-f0-9]{64}", event["eventId"]) is not None
            and type(event["at"]) is int and event["at"] > 0)


def encode_event(event):
    if not validate_event(event):
        raise ValueError("Invalid identity event")
    return json.dumps(event, sort_keys=True, separators=(",", ":"))


def publish(owner, operation, decision):
    event = dict(owner=owner, operation=operation, decision=decision,
                 eventId=secrets.token_hex(32), at=int(time.time()))
    message = encode_event(event)
    # Native journal fields. Keep the payload free of request data, arguments and identifiers.
    # Match the parent PID privately against the observed invocation on this boot.
    # A user field alone cannot authenticate the writer or prove the operation.
    data = ("SYSLOG_IDENTIFIER=homelab-identity\nPRIORITY=5\nSYSLOG_FACILITY=10\n"
            f"HOMELAB_DECISION_PID={os.getppid()}\nMESSAGE={message}\n")
    with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as writer:
        writer.setblocking(False)
        writer.sendto(data.encode("ascii"), JOURNAL)


if __name__ == "__main__":
    try:
        publish(*sys.argv[1:])
    except (OSError, ValueError, TypeError):
        sys.exit(1)
