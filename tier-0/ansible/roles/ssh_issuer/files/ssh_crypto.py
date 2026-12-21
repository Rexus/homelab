"""OpenSSH operations for the human SSH issuer. No private key files are accepted."""

import base64
import ipaddress
import os
from pathlib import Path
import re
import stat
import subprocess
import tempfile


NAMESPACE = "homelab-ssh-v1"
MAX_TTL = 300
_KEY_TYPE = "ecdsa-sha2-nistp256"


def _keygen(*args, data=b"", agent=None):
    env = {"LC_ALL": "C", "TZ": "UTC", "SSH_ASKPASS_REQUIRE": "never"}
    if agent:
        env["SSH_AUTH_SOCK"] = agent
    try:
        result = subprocess.run(
            ["/usr/bin/ssh-keygen", *args], input=data, capture_output=True,
            env=env, timeout=10, start_new_session=True,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise RuntimeError("OpenSSH helper unavailable") from exc
    if result.returncode:
        raise ValueError("OpenSSH refused the operation")
    return result.stdout


def normalize_key(key: str) -> str:
    """Return one canonical P-256 public key. Comments never become signer policy."""
    if not isinstance(key, str) or len(key) > 4096:
        raise ValueError("Invalid public key")
    match = re.fullmatch(r"ecdsa-sha2-nistp256[ \t]+([A-Za-z0-9+/]+=*)(?:[ \t]+[^\r\n\x00]*)?\r?\n?", key)
    if not match:
        raise ValueError("Expected one OpenSSH P-256 public key")
    encoded = match[1]
    if base64.b64encode(base64.b64decode(encoded, validate=True)).decode() != encoded:
        raise ValueError("Noncanonical public key")
    normalized = f"{_KEY_TYPE} {encoded}"
    # OpenSSH validates the encoded key and its curve, independent of the text prefix.
    _keygen("-l", "-f", "-", data=(normalized + "\n").encode())
    return normalized


def verify_device(key: str, message: bytes, signature: bytes) -> None:
    """Verify possession of the registered key over the broker's exact challenge bytes."""
    if not isinstance(message, bytes) or not 1 <= len(message) <= 65536:
        raise ValueError("Invalid challenge")
    if not isinstance(signature, bytes) or not 1 <= len(signature) <= 8192:
        raise ValueError("Invalid proof")
    public = normalize_key(key)
    with tempfile.TemporaryDirectory(prefix="device-proof-") as directory:
        allowed = Path(directory) / "allowed"
        signed = Path(directory) / "signature"
        allowed.write_text(f"workstation {public}\n", encoding="ascii")
        signed.write_bytes(signature)
        _keygen("-Y", "verify", "-f", allowed, "-I", "workstation", "-n", NAMESPACE,
                "-s", signed, data=message)


def _ca_pin(path):
    """Read the operator's public pin once. Pass only the validated text to OpenSSH."""
    if not isinstance(path, (str, Path)) or not Path(path).is_absolute():
        raise ValueError("Require an absolute public CA path")
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as stream:
            attributes = os.fstat(fd)
            if (not stat.S_ISREG(attributes.st_mode) or attributes.st_mode & 0o022
                    or attributes.st_uid not in (0, os.geteuid()) or attributes.st_size > 4096):
                raise ValueError("Unsafe public CA file")
            return normalize_key(stream.read(4097).decode("utf-8"))
    except OSError as exc:
        raise RuntimeError("Public CA unavailable") from exc


def sign_certificate(ca_path: str, key: str, uid: str, audience: str, role: str, listener: str,
                     source: str, serial: int, valid_after: int, valid_before: int) -> str:
    """Sign one listener grant after the broker has checked current authorization and expiry."""
    if (not isinstance(uid, str) or not re.fullmatch(r"[a-z][a-z0-9_-]{0,26}", uid)
            or uid in ("root", "automation", "ansible", "admin", "nobody") or uid.endswith("_adm")):
        raise ValueError("Ordinary user required")
    if (audience not in ("tier0", "tier1", "tier2") or role not in ("jump", "target")
            or (role == "jump" and audience == "tier2")
            or not isinstance(listener, str) or not re.fullmatch(r"[a-z][a-z0-9-]{0,62}", listener)):
        raise ValueError("Invalid listener selection")
    if (not isinstance(source, str) or str(ipaddress.IPv4Address(source)) != source
            or int(source.split(".")[0]) not in range(1, 224) or source.startswith("127.")):
        raise ValueError("Expected a single workstation or jump IPv4 address")
    if (type(serial) is not int or not 0 < serial < 2**64
            or type(valid_after) is not int or type(valid_before) is not int
            or not 0 < valid_after < valid_before < 2**63 or valid_before - valid_after > MAX_TTL):
        raise ValueError("Invalid serial or validity interval")

    device = normalize_key(key)
    ca = _ca_pin(ca_path)
    if ca == device:
        raise ValueError("A device cannot be the SSH authority")
    agent = os.environ.get("SSH_AUTH_SOCK", "")
    if not os.path.isabs(agent):
        raise RuntimeError("Missing issuer agent")

    principal = f"{uid}@{audience}:{role}:{listener}"
    permission = "permit-port-forwarding" if role == "jump" else "permit-pty"
    with tempfile.TemporaryDirectory(prefix="user-cert-") as directory:
        public = Path(directory) / "device.pub"
        pin = Path(directory) / "ca.pub"
        public.write_text(device + "\n", encoding="ascii")
        pin.write_text(ca + "\n", encoding="ascii")
        # Absolute epoch seconds avoid timezone shifts or a relative TTL restarting at signing.
        _keygen("-q", "-U", "-s", pin, "-I", f"homelab-{serial}", "-z", str(serial),
                "-n", principal, "-V", f"{valid_after:#x}:{valid_before:#x}",
                "-O", "clear", "-O", f"source-address={source}/32", "-O", permission,
                public, agent=agent)
        certificate = Path(directory) / "device-cert.pub"
        _keygen("-L", "-f", certificate)
        kind, payload, *_ = certificate.read_text(encoding="ascii").split()
        if kind != f"{_KEY_TYPE}-cert-v01@openssh.com":
            raise RuntimeError("Unexpected certificate type")
        return f"{kind} {payload}"
