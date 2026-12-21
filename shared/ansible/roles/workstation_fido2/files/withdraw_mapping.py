#!/usr/bin/python3 -ISB
"""Prepare a reduced candidate for the existing FIDO2 review. Never activate a mapping."""

import argparse
import base64
from contextlib import suppress
import hashlib
import os
from pathlib import Path
import pwd
import re
import socket
import stat
import subprocess
import sys
import tempfile


ROOT = Path("/etc/homelab-fido2")
PAM = Path("/etc/pam.d")


def require(condition):
    if not condition:
        raise ValueError("Unexpected local registration or policy")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def read(path, modes):
    info = path.lstat()
    require(path.resolve() == path and stat.S_ISREG(info.st_mode) and info.st_nlink == 1
            and info.st_uid == os.geteuid() and stat.S_IMODE(info.st_mode) in modes
            and 0 < info.st_size <= 1048576)
    return path.read_bytes()


def roster(data):
    # Accept only the enrollment helper's two independently registered credentials per UID.
    handles, keys = set(), set()
    rows = {}
    require(data.endswith(b"\n") and b"\r" not in data)
    for line in data[:-1].decode("ascii").split("\n"):
        uid, primary, spare = line.split(":")
        require(re.fullmatch(r"[a-z][a-z0-9_-]{0,26}", uid)
                and uid not in {"root", "admin", "automation", "ansible", "nobody"}
                and not uid.endswith("_adm") and uid not in rows)
        for credential in (primary, spare):
            handle_text, key_text, algorithm, flags = credential.split(",")
            require(algorithm == "es256" and flags == "+presence+pin")
            handle = base64.b64decode(handle_text, validate=True)
            key = base64.b64decode(key_text, validate=True)
            require(handle and handle not in handles and len(key) == 64 and key not in keys)
            handles.add(handle)
            keys.add(key)
        rows[uid] = line + "\n"
    return rows


def verify_accounts(rows, expected):
    require(rows and list(rows) == expected)
    numbers = set()
    for uid in rows:
        account = pwd.getpwnam(uid)
        require(account.pw_name == uid and account.pw_uid >= 1000 and account.pw_uid not in numbers)
        numbers.add(account.pw_uid)


def reduced(data, removed, retain):
    rows = roster(data)
    require(removed in rows)
    del rows[removed]
    verify_accounts(rows, retain)
    return "".join(rows.values()).encode("ascii")


def current_generation():
    """Only the selector may be a symlink. Its target stays inside the private registry."""
    selector = ROOT / "current"
    info = selector.lstat()
    require(stat.S_ISLNK(info.st_mode) and info.st_uid == os.geteuid() and info.st_nlink == 1)
    target = os.readlink(selector)
    require(re.fullmatch("generations/[a-f0-9]{64}", target))
    require(selector.resolve(strict=True) == ROOT / target)
    return ROOT / target


def active_block(service, host, source):
    start = "# BEGIN HOMELAB LOCAL FIDO2\n"
    end = "# END HOMELAB LOCAL FIDO2\n"
    content = read(PAM / service, {0o644, 0o600}).decode()
    require(content.startswith(start) and content.count("HOMELAB LOCAL FIDO2") == 2 and end in content)
    block = content[len(start):content.index(end)]
    line = (f"auth [success=1 default=bad] pam_u2f.so authfile={source} origin=pam://{host} "
            "pinverification=1 userverification=0 userpresence=1 cue")
    require(block.count("pam_u2f.so") == 1 and line in block.splitlines())
    return block


def prepare(host, uid, approved_sha256, retain, stage=None):
    require(host == socket.getfqdn() and re.fullmatch(r"[a-z0-9][a-z0-9.-]{1,250}[a-z0-9]", host)
            and re.fullmatch(r"[a-f0-9]{64}", approved_sha256))
    directory = ROOT.lstat()
    require(ROOT.resolve() == ROOT and stat.S_ISDIR(directory.st_mode)
            and directory.st_uid == os.geteuid() and stat.S_IMODE(directory.st_mode) == 0o700)
    source = ROOT / ("approved-" + approved_sha256)
    original = read(source, {0o600})
    require(sha256(original) == approved_sha256)
    if any(os.path.lexists(ROOT / name) for name in ("policy.json", "current", "generations")):
        # A reviewed candidate must be reduced from the shared active generation.
        generation = current_generation()
        require(read(generation / "mapping", {0o400}) == original)
        source = ROOT / "current/mapping"
    block = active_block("login", host, source)
    require(block == active_block("gdm-password", host, source))
    data = reduced(original, uid, retain)
    digest = sha256(data)
    if stage is not None:
        require(stage == digest)
        # Match the role's host and ordered roster selection, then compare the staged PAM service.
        pending = ROOT / ("pending-" + sha256(":".join([host, *retain]).encode("ascii")))
        expected = block.replace(f"authfile={source}", f"authfile={pending}")
        require(read(PAM / "homelab-fido2-test", {0o644}) == expected.encode())
        # Link only a complete file. An existing candidate or symlink blocks the operation.
        with tempfile.NamedTemporaryFile(dir=ROOT) as temp:
            temp.write(data)
            temp.flush()
            os.fsync(temp.fileno())
            os.link(temp.name, pending, follow_symlinks=False)
        require(read(pending, {0o600}) == data)
    return digest


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    for key in ("host", "uid", "approved-sha256"):
        parser.add_argument("--" + key, required=True)
    parser.add_argument("--retain", nargs="+", required=True, help="All remaining ordinary UIDs in order")
    parser.add_argument("--stage", metavar="REVIEWED_SHA256")
    args = parser.parse_args()
    if (os.getresuid() != (0, 0, 0) or not sys.stdin.isatty() or not sys.stdout.isatty()
            or os.getenv("SSH_CONNECTION") or os.getenv("SSH_CLIENT")):
        sys.exit("Use the supervised root console on the enrolled workstation.")
    os.umask(0o077)
    outcome = "refused"
    try:
        digest = prepare(**vars(args))
        outcome = "staged"
    except (OSError, KeyError, ValueError):
        sys.exit("Candidate refused. Check the original snapshot, both services, roster and pending selection.")
    finally:
        if args.stage is not None:
            with suppress(OSError, subprocess.SubprocessError):
                helper = Path("/usr/local/libexec/homelab/identity_event.py")
                for component in (*reversed(helper.parents), helper):
                    info = component.lstat()
                    kind = stat.S_ISREG if component == helper else stat.S_ISDIR
                    if info.st_uid != 0 or info.st_mode & 0o022 or not kind(info.st_mode):
                        raise PermissionError("Untrusted event adapter")
                subprocess.run([str(helper),
                                "workstation-fido2", "withdraw", outcome],
                               stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               env={}, timeout=1, check=False)
    print("Staged" if args.stage else "Review only", "reviewed_sha256", digest)


if __name__ == "__main__":
    main()
