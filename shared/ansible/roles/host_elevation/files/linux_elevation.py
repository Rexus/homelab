#!/usr/bin/python3 -ISB
"""Use one protected decision from su authentication or the no-argument sudo entry."""

from contextlib import suppress
import os
from pathlib import Path
import pwd
import re
import stat
import subprocess
import sys
import time


HOME = Path("/etc/homelab/elevation")
SCRIPT = Path("/usr/local/libexec/homelab/linux_elevation.py")
ENV = {"PATH": "/usr/sbin:/usr/bin", "LANG": "C", "HOME": "/root"}


def require(condition):
    if not condition:
        raise ValueError("Unapproved invocation")


def protected(path, directory=False):
    """Reject symlinks and untrusted owners or write access along the whole path."""
    for item in (path, *path.parents):
        info = item.lstat()
        kind = stat.S_ISREG if item == path and not directory else stat.S_ISDIR
        require(kind(info.st_mode) and info.st_uid == 0 and not info.st_mode & 0o022)


def audit_number(field):
    value = Path("/proc/self", field).read_text(encoding="ascii").removesuffix("\n")
    require(re.fullmatch(r"[1-9][0-9]{0,9}", value) and int(value) < 4294967295)
    return value


def identities(args, env):
    # These are set by the kernel on SSH admission and retained across both transitions.
    original = pwd.getpwuid(int(audit_number("loginuid")))
    session = audit_number("sessionid")
    login = original.pw_name
    require(re.fullmatch(r"[a-z][a-z0-9_-]{0,26}", login)
            and not login.endswith("_adm") and login not in {"root", "admin", "automation", "ansible", "nobody"})
    admin = login + "_adm"
    paired = pwd.getpwnam(admin)
    require(original.pw_uid != paired.pw_uid and paired.pw_name == admin
            and pwd.getpwnam(login).pw_uid == original.pw_uid
            and pwd.getpwuid(paired.pw_uid).pw_name == admin
            and all(record.pw_uid >= 1000 and record.pw_uid != 65534 and record.pw_gid > 0
                    for record in (original, paired)))
    if args == ["switch"]:
        require(env["PAM_TYPE"] == "auth" and env["PAM_SERVICE"] in ("su", "su-l")
                and env["PAM_RUSER"] == login and env["PAM_USER"] == admin)
        action = "switch"
    else:
        require(not args and env["SUDO_COMMAND"] == str(SCRIPT) and env["SUDO_USER"] == admin
                and env["SUDO_UID"] == str(paired.pw_uid))
        action = "sudo"
    return login, session, action, admin, original.pw_uid, paired.pw_uid


def select(args, env, consume, commands, switch_observer=None):
    original = identities(args, env)
    login, session, action, admin = original[:4]

    def validate(decision):
        require(identities(args, env) == original)
        require((decision["login"], decision["session"], decision["action"], decision["admin"])
                == (login, session, action, admin))
        argv = decision["argv"]
        if action == "switch":
            require(argv == [])
        else:
            # Never accept command names, arguments or paths from the sudo caller.
            require(argv in commands.values())
            protected(Path(argv[0]))

    # Check before authorization, again inside the release transaction after
    # receipt verification, and at the final handoff to PAM or the dispatcher.
    decision = consume(HOME, login, session, action, admin, validate=validate)
    try:
        if action == "switch":
            # The marker reports the authorization. PAM handoff may still fail.
            if switch_observer:
                switch_observer()
            from elevation_state import check_handoff
            check_handoff(HOME, decision)
        validate(decision)
        deadline = decision["expires"]
        if action == "switch":
            deadline = min(deadline, decision["until"])
        require(decision["created"] <= int(time.time()) < deadline)
        return decision["argv"]
    except Exception:
        if action == "switch":
            from elevation_state import cancel_handoff
            cancel_handoff(HOME, decision)
        raise


def authorize(args, env, consume, commands, observe=None):
    outcome = "refused"

    def switch_observer():
        nonlocal observe
        if observe:
            notify, observe = observe, None
            notify("switch", "authorized")

    try:
        argv = select(args, env, consume, commands, switch_observer)
        outcome = "authorized"
        if not argv:
            return 0
        # A local journal adapter must not delay dispatch of a live permit.
        return subprocess.run(argv, env=ENV, cwd="/", stdin=subprocess.DEVNULL,
                              close_fds=True, timeout=15, check=False).returncode
    finally:
        if observe and args in (["switch"], []):
            observe("switch" if args else "sudo", outcome)


def main():
    require(sys.flags.isolated and sys.flags.no_site and os.getresuid() == (0, 0, 0)
            and Path(__file__) == SCRIPT and sys.argv[0] == str(SCRIPT))
    os.umask(0o077)
    os.chdir("/")
    env = dict(os.environ)
    os.environ.clear()
    os.environ.update(ENV)
    protected(HOME, directory=True)
    require(stat.S_IMODE(HOME.lstat().st_mode) == 0o700)
    for name in (SCRIPT.name, "elevation_commands.py", "elevation_state.py", "target_receipt.py", "audit_receipt.py"):
        protected(SCRIPT.with_name(name))
    sys.path.insert(0, str(SCRIPT.parent))
    from elevation_commands import COMMANDS
    from elevation_state import consume

    def observe(operation, outcome):
        with suppress(OSError, ValueError, subprocess.SubprocessError):
            helper = Path("/usr/local/libexec/homelab/identity_event.py")
            protected(helper)
            subprocess.run([str(helper),
                            "target-authorization", operation, outcome],
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                           env={}, timeout=1, check=False)

    return authorize(sys.argv[1:], env, consume, COMMANDS, observe)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        sys.exit("Elevation denied.")
