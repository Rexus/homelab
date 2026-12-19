"""Check VM sizing against the actual tier modules and a changing Shared catalog."""

import json
from pathlib import Path
import re
import sys
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "shared/scripts"))
from guest_sizes import resolve_size, vm_sizes
from proxmox_capacity import Rejected


class GuestSizes(unittest.TestCase):
    def test_vm_profile_keys_agree_with_all_linux_tiers(self):
        sizes = vm_sizes()
        for tier in ("tier-0", "tier-1", "tier-2"):
            module = ROOT / tier / "terraform/modules/vm"
            source = (module / "variables.tf").read_text(encoding="utf-8")
            size = source.split('variable "size" {', 1)[1].split('], var.size)', 1)[0]
            keys = re.findall(r'^\s*"([^"]+)",?\s*$', size, re.MULTILINE)
            self.assertEqual(set(keys), sizes.keys(), tier)
        for key, row in sizes.items():
            self.assertEqual(resolve_size(key, sizes=sizes), (row["cores"], row["memory"]))

    def test_resolution_uses_current_vm_values_and_only_overrides_supplied_fields(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "guest-sizes.json"
            with patch("guest_sizes.CATALOG", path):
                with self.assertRaises(Rejected):
                    vm_sizes()
                catalog = {"vm": {"example": {"cores": 3, "memory": 8192}},
                           "lxc": {"example": {"cores": 1, "memory": 1024}}}
                path.write_text(json.dumps(catalog))
                self.assertEqual(resolve_size("example", cores=4), (4, 8192))
                self.assertEqual(resolve_size("example", memory_mib=6144), (3, 6144))
                catalog["vm"]["example"]["cores"] = 6
                path.write_text(json.dumps(catalog))
                self.assertEqual(resolve_size("example"), (6, 8192))
                for malformed in ("{}", '{"vm":{}}', '{"vm": {"bad":{"cores":true,"memory":1024}}}',
                                  '{"vm":{"bad":{"cores":2,"memory":1024,"cores":3}}}'):
                    path.write_text(malformed)
                    with self.assertRaises(Rejected):
                        vm_sizes()

    def test_explicit_and_partial_overrides_preserve_talos_minima(self):
        sizes = {"example": {"cores": 2, "memory": 4096}}
        self.assertEqual(resolve_size(None, cores=3, memory_mib=8192, sizes=sizes, talos=True), (3, 8192))
        for kwargs in ({"cores": 0}, {"cores": True}, {"memory_mib": -1}, {"memory_mib": 1.5},
                       {"talos": True, "cores": 1}, {"talos": True, "memory_mib": 4095}):
            with self.subTest(kwargs=kwargs), self.assertRaises(Rejected):
                resolve_size("example", sizes=sizes, **kwargs)
        with self.assertRaises(Rejected):
            resolve_size("missing", sizes=sizes, cores=3, memory_mib=8192)
        with self.assertRaises(Rejected):
            resolve_size("missing", sizes=sizes, cores=3, talos=True)
