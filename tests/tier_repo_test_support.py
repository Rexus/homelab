"""Workspace-local fixtures shared by repository generator checks."""

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

UPSTREAM = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(UPSTREAM / "scripts/tier-repos"))


def isolated_identity_cli(source, work):
    """Keep simulated decisions away from any installed identity journal adapter."""
    tools = Path(work) / "identity-cli"
    tools.mkdir(mode=0o700, exist_ok=True)
    adapter = "/usr/local/libexec/homelab/identity_event.py"
    original = Path(source).read_text()
    text = original.replace(f'"{adapter}"', repr(str(tools / "absent/identity_event.py")))
    if text == original or adapter in text:
        raise AssertionError("Recheck this CLI's journal boundary before using the fixture")
    target = tools / Path(source).name
    target.write_text(text)
    return target


def template_guest_roots():
    """The connected ceremony builder uses a template. The offline session boots an ISO."""
    roots = {(tier, setup) for tier in range(3)
             for setup in (UPSTREAM / f"tier-{tier}/.deployment-setups").read_text().splitlines()}
    roots.remove((0, "ceremony"))
    return roots


class TierRepositoryTestCase(unittest.TestCase):
    def setUp(self):
        temp_root = UPSTREAM / ".tmp"
        temp_root.mkdir(exist_ok=True)
        self.temp = tempfile.TemporaryDirectory(prefix="tier-repos-", dir=temp_root)
        self.addCleanup(self.temp.cleanup)
        self.parent = Path(self.temp.name) / "workspace with spaces"
        self.root = self.parent / "verify-iac"

    def generate(self, *args):
        return subprocess.run(
            [sys.executable, str(UPSTREAM / "scripts/tier-repos/generate.py"),
             "--root", str(self.parent), "--prefix", "verify", *args],
            capture_output=True, text=True, check=True,
        )
