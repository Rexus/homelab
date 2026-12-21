#!/usr/bin/python3 -I
"""Provision a workstation key locally or prove possession to the SSH issuer."""

import argparse
import json
import os
from pathlib import Path
import pwd
import re
import socket
import stat
import subprocess
import sys
import tempfile
import time


MODULE = "/usr/lib64/pkcs11/libtpm2_pkcs11.so"
NAMESPACE = "homelab-ssh-v1"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_local(path):
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
        info = os.fstat(stream.fileno())
        require(stat.S_ISREG(info.st_mode) and info.st_uid == os.getuid() and not info.st_mode & 0o077
                and info.st_size <= 8192, "Expected a small private file belonging to this user.")
        return stream.read(8193)


def public_key(data):
    lines = data.decode("ascii").splitlines()
    require(len(lines) == 1, "Expected exactly one public key.")
    parts = lines[0].split()
    require(len(parts) >= 2 and parts[0] == "ecdsa-sha2-nistp256" and
            re.fullmatch(r"[a-zA-Z0-9+/]+=*", parts[1]), "Expected a P-256 SSH public key.")
    key = " ".join(parts[:2])
    result = subprocess.run(["/usr/bin/ssh-keygen", "-lf", "-"], input=(key + "\n").encode(),
                            capture_output=True, check=True, timeout=10)
    require(result.stdout.startswith(b"256 SHA256:") and b"(ECDSA)" in result.stdout, "Invalid SSH key.")
    return key, result.stdout.split()[1].decode("ascii")


def provision(directory):
    """Create on the selected, independently initialized token. Never initialize or reset one."""
    store = directory / "tpm"
    output = directory / "device.pub"
    info = store.lstat()
    require(stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid() and not info.st_mode & 0o077
            and not os.path.lexists(output), "Expected a private token store and no registered device key.")
    require(stat.S_ISCHR(os.lstat("/dev/tpmrm0").st_mode), "Missing kernel TPM interface.")
    environment = {"PATH": "/usr/bin", "HOME": str(Path.home()), "TPM2_PKCS11_STORE": str(store),
                   "TPM2_PKCS11_TCTI": "device:/dev/tpmrm0"}
    require(input("Confirm an empty token and supervised TPM generation. Type generate: ") == "generate",
            "Cancelled.")
    subprocess.run(["/usr/bin/pkcs11-tool", "--module", MODULE, "--token-label", "homelab-ssh",
                    "--login", "--keypairgen", "--key-type", "EC:prime256v1", "--usage-sign",
                    "--sensitive", "--label", "device"], env=environment, check=True, timeout=180)
    result = subprocess.run(["/usr/bin/ssh-keygen", "-D", MODULE], env=environment,
                            stdout=subprocess.PIPE, check=True, timeout=30)
    key, fingerprint = public_key(result.stdout)
    with output.open("x", encoding="ascii") as stream:
        stream.write(key + "\n")
    print("Verify the device fingerprint and TPM provenance independently:", fingerprint)


def check_time(expires):
    now = int(time.time())
    require(type(expires) is int and now < expires <= now + 120, "Expired or excessive challenge lifetime.")


def prove(args, directory):
    key, fingerprint = public_key(read_local(directory / "device.pub"))
    require(args.purpose and args.audience and args.subject and args.issuer, "Specify identity and purpose.")
    require(re.fullmatch(r"https://[a-z0-9][a-z0-9.-]*(?::[0-9]{1,5})?/realms/[a-zA-Z0-9_-]+", args.issuer)
            and not args.issuer.lower().endswith("/master")
            and re.fullmatch(r"[a-zA-Z0-9-]{1,128}", args.subject), "Invalid issuer or subject.")
    if args.purpose == "enroll":
        require(args.target is None and args.jump is None, "Enrollment cannot request access.")
    else:
        require(args.target and bool(args.jump) == (args.audience != "tier2") and args.jump != args.target,
                "Expected a target and the correct route for its tier.")
    for name in (args.target, args.jump):
        require(name is None or re.fullmatch("[a-z][a-z0-9-]{0,62}", name), "Invalid listener.")

    data = read_local(args.challenge)
    request = json.loads(data.decode("ascii"))
    require(isinstance(request, dict) and isinstance(request.get("nonce"), str)
            and re.fullmatch("[a-f0-9]{64}", request["nonce"]), "Invalid challenge.")
    expires = request.get("expires")
    check_time(expires)
    expected = dict(version=1, purpose=args.purpose, issuer=args.issuer, uid=args.uid,
                    subject=args.subject, device=args.device, key=key, audience=args.audience,
                    target=args.target, jump=args.jump, nonce=request["nonce"], expires=expires)
    canonical = json.dumps(expected, separators=(",", ":"), sort_keys=True) + "\n"
    require(data == canonical.encode("ascii"), "Challenge does not match the selected device and request.")
    agent = os.environ.get("SSH_AUTH_SOCK")
    require(agent and os.path.isabs(agent) and stat.S_ISSOCK(os.lstat(agent).st_mode)
            and os.lstat(agent).st_uid == os.getuid(), "Use a dedicated local agent.")
    output = Path(str(args.challenge) + ".sig")
    require(not os.path.lexists(output), "Signature output already exists.")
    print(f"Device key {fingerprint}\n{canonical}", end="")
    require(input(f"Type {args.purpose} to sign or press Enter to cancel: ") == args.purpose, "Cancelled.")
    check_time(expires)
    # Sign the reviewed bytes from memory. Only the canonical public key reaches ssh-keygen.
    with tempfile.TemporaryDirectory() as temp:
        selected = Path(temp) / "device.pub"
        selected.write_text(key + "\n", encoding="ascii")
        proof = subprocess.run(["/usr/bin/ssh-keygen", "-Y", "sign", "-n", NAMESPACE, "-f", str(selected)],
                               input=data, capture_output=True, check=True, timeout=30,
                               start_new_session=True,
                               env={"PATH": "/usr/bin", "SSH_AUTH_SOCK": agent, "SSH_ASKPASS_REQUIRE": "never"})
    check_time(expires)
    with output.open("xb") as stream:
        stream.write(proof.stdout)
    print("Return the detached .sig file to the selected issuer.")


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("challenge", type=Path, nargs="?")
    parser.add_argument("--provision", action="store_true")
    parser.add_argument("--uid", required=True)
    parser.add_argument("--device", required=True)
    parser.add_argument("--purpose", choices=["enroll", "issue"])
    parser.add_argument("--audience", choices=["tier0", "tier1", "tier2"])
    for field in ("issuer", "subject", "target", "jump"):
        parser.add_argument("--" + field)
    args = parser.parse_args()
    os.umask(0o077)
    require(sys.stdin.isatty() and sys.stdout.isatty() and not os.getenv("SSH_CONNECTION")
            and not os.getenv("SSH_CLIENT"), "Run locally at the workstation console.")
    user = pwd.getpwuid(os.getuid())
    require(user.pw_uid >= 1000 and user.pw_name == args.uid and os.geteuid() == user.pw_uid
            and re.fullmatch("[a-z][a-z0-9_-]{0,26}", args.uid) and not args.uid.endswith("_adm")
            and args.uid not in {"root", "admin", "automation", "ansible", "nobody"},
            "Expected the current ordinary account.")
    require(socket.getfqdn() == args.device and re.fullmatch("[a-z0-9][a-z0-9.-]{1,250}[a-z0-9]", args.device),
            "Workstation mismatch.")
    directory = Path(user.pw_dir) / ".ssh" / "human-access"
    for path in (directory.parent, directory):
        info = path.lstat()
        require(stat.S_ISDIR(info.st_mode) and info.st_uid == user.pw_uid and not info.st_mode & 0o077,
                "Expected user-owned private SSH directories.")
    if args.provision:
        require(all(v is None for v in (args.challenge, args.purpose, args.audience, args.issuer,
                                         args.subject, args.target, args.jump)), "Provision separately.")
        provision(directory)
    else:
        require(args.challenge, "Select a local challenge file.")
        prove(args, directory)


if __name__ == "__main__":
    try:
        main()
    except (OSError, EOFError, ValueError, RecursionError, subprocess.SubprocessError) as error:
        sys.exit(f"Workstation operation refused ({type(error).__name__}). Check local policy and hardware.")
