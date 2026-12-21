"""Closed operations shared by the target dispatcher and independent evidence checker."""

COMMANDS = {
    "showEffectiveUid": ["/usr/bin/id", "-u"],
    "checkSshService": ["/usr/bin/systemctl", "--no-pager", "is-active", "sshd.service"],
}
# An assessment identity only. This profile never dispatches an unrestricted request.
ROOT_SHELL = ["/usr/bin/sudo", "-i"]
