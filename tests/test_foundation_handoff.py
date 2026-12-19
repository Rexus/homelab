"""Private synthetic findings for the Foundation to Stage 1 decision."""

from contextlib import redirect_stdout
from copy import deepcopy
from datetime import datetime, timedelta, timezone
from io import StringIO
from itertools import product
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

if sys.platform == "linux":
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
    import check_foundation as gate
    from check_foundation import baseline


@unittest.skipUnless(sys.platform == "linux", "Tier 0 uses Linux advisory locks")
class FoundationHandoff(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.paths = {key: Path(work.name) / key for key in ("request", "observations", "trial", "registry", "catalog")}
        self.now = datetime.now(timezone.utc)
        self.endpoint = "https://pve.example.invalid:8006"
        self.catalog = dict(title="rocky", node_name="pve01", family="redhat", tags=["linux"], bios="ovmf",
                            machine="q35", scsi_hardware="virtio-scsi-single", efi_pre_enrolled_keys=True,
                            tpm_state_present=False)
        self.select()
        source = dict(templateVmid=9101, templateNode="pve01", templateTitle="rocky", imageSHA256="a"*64,
                      candidateSHA256="b"*64, endpointSHA256=baseline.endpoint_hash(self.endpoint),
                      consumerSHA256=baseline.consumer_hash(self.catalog), planSHA256="c"*64, publishedAt=self.ago(90))
        self.trial = dict(source, profileRevision="linux-1", cloneVmid=710, observedImageSHA256=source["imageSHA256"],
                          observedAt=self.ago(60), approvedAt=self.ago(45), expiresAt=self.ago(-500),
                          approvedBy="tier-0", changeId="change-1", rollback="previous",
                          checks=dict.fromkeys(baseline.QUALIFICATION_CHECKS, True))
        row = dict(source, profileRevision="linux-1", evidenceSHA256=baseline.digest(self.trial),
                   qualifiedAt=self.trial["approvedAt"])
        self.revision = row["revision"] = baseline._revision(row)
        self.registry = dict(version=1, active={"9101": self.revision}, revisions={self.revision: row},
                             candidates={"linux": source})
        self.state = dict(lineage="original", serial=17, bindingsSHA256="f"*64)
        self.prepare()

    def ago(self, seconds):
        return (self.now - timedelta(seconds=seconds)).isoformat()

    def select(self, vmid=9101):
        self.paths["catalog"].write_text(f"default_linux_vm_template_id = {json.dumps(vmid)}\n"
                                          f'proxmox_template_catalog = {json.dumps({"9101": self.catalog})}\n')

    def prepare(self, host="manual-vm", route="connected", state="fresh"):
        self.request = dict(installation="example", attempt="a1", root="tier-2/cache", environment="lab",
                            modelRevision="m1", implementationRevision="i1", executionHost="operator-host",
                            workspaceId="workspace-01", endpoint=self.endpoint, hostKind=host, route=route,
                            state=state, sourceSHA256="d"*64, startedAt=self.ago(200), maxAgeSeconds=120)
        if state == "existing":
            self.request["expectedState"] = self.state
        binding = gate.fingerprint(json.dumps(self.request).encode())

        def finding(key, **data):
            return dict(requestSHA256=binding, observedAt=self.ago(5), operator="admin", result="passed",
                        evidenceSHA256=baseline.digest(key), **data)

        self.checks = {key: finding(key) for key in ("protectedAccess", "hostSecurity", "tools", "ssh",
                                                     "independentAccess")}
        self.checks.update(identity=finding("identity", host="operator-host", kind=host),
                           apiTrust=finding("trust", endpoint=self.endpoint), workspace=finding("work", id="workspace-01"),
                           writer=finding("writer", authorizedHosts=["operator-host"], otherWritersExcluded=True),
                           guestRestore=finding("restore", cloneVmid=710, revision=self.revision, bootVerified=True))
        self.checks[route] = finding(route, sourceSHA256="d"*64)
        if host == "manual-vm":
            self.checks["identity"]["vmid"] = 133
            self.checks["fullClone"] = finding("manual", sourceVmid=9300, guestVmid=133, independentDisk=True)
        if state == "fresh":
            self.checks.update(backendAbsent=finding("backend", matches=0),
                               inventoryAbsent=finding("inventory", matches=0),
                               custodyRehearsal=finding("rehearsal", original=self.state,
                                                        restored=deepcopy(self.state), isolated=True))
        else:
            self.checks["originalStateRecovery"] = finding("state", restored=deepcopy(self.state))

    def assess(self, expected="withheld"):
        for key, data in (("registry", dict(self.registry, registrySHA256=baseline.digest(self.registry))),
                          ("trial", self.trial), ("request", self.request), ("observations", self.checks)):
            self.paths[key].write_text(json.dumps(data))
        self.paths["registry"].chmod(0o600)
        before = {key: path.read_bytes() for key, path in self.paths.items()}
        stdout = StringIO()
        with redirect_stdout(stdout):
            status = gate.main([arg for key, path in self.paths.items() for arg in ("--"+key, str(path))])
        result = json.loads(stdout.getvalue())
        self.assertEqual(result["status"], expected, result)
        self.assertEqual(status, int(expected != "ready"))
        self.assertEqual(before, {key: path.read_bytes() for key, path in self.paths.items()})
        return result

    def test_execution_acquisition_and_state_variants(self):
        for host, route, state in product(("manual-vm", "existing-linux"), ("connected", "offline"), ("fresh", "existing")):
            with self.subTest(host=host, route=route, state=state):
                self.prepare(host, route, state)
                result = self.assess("ready")
                self.assertEqual(result["revision"], self.revision)
                self.assertEqual(result["templateVmid"], 9101)
                self.checks["offline" if route == "connected" else "connected"] = self.checks.pop(route)
                self.assess()

    def test_all_required_findings_are_current_and_in_scope(self):
        for key in tuple(self.checks):
            with self.subTest(key=key):
                row = self.checks.pop(key)
                self.assess()
                self.checks[key] = row
        for changes in (dict(observedAt=self.ago(150)), dict(observedAt=self.ago(-100)),
                        dict(result="skipped"), dict(result="failed"), dict(requestSHA256="0"*64)):
            with self.subTest(changes=changes), patch.dict(self.checks["tools"], changes):
                self.assess()
        for key in ("attempt", "installation", "root", "environment", "modelRevision", "implementationRevision", "state"):
            with self.subTest(key=key), patch.dict(self.request, {key: "changed"}):
                self.assess()

    def test_bootstrap_trust_and_clone_are_bound_to_actual_subject(self):
        for key, changes in (("fullClone", dict(independentDisk=False)), ("identity", dict(vmid=135)),
                             ("identity", dict(host="other")), ("workspace", dict(id="other")),
                             ("apiTrust", dict(endpoint="https://other.invalid")),
                             ("connected", dict(sourceSHA256="a"*64)), ("guestRestore", dict(cloneVmid=711)),
                             ("guestRestore", dict(bootVerified=False)), ("guestRestore", dict(revision="1"*64))):
            with self.subTest(key=key), patch.dict(self.checks[key], changes):
                self.assess()

    def test_missing_state_does_not_make_a_root_fresh(self):
        for key, changes in (("writer", dict(authorizedHosts=["operator-host", "previous"])),
                             ("writer", dict(otherWritersExcluded=False)), ("backendAbsent", dict(matches=1)),
                             ("inventoryAbsent", dict(evidenceSHA256=self.checks["backendAbsent"]["evidenceSHA256"])),
                             ("custodyRehearsal", dict(isolated=False)),
                             ("custodyRehearsal", dict(restored=dict(self.state, serial=12)))):
            with self.subTest(key=key), patch.dict(self.checks[key], changes):
                self.assess()
        self.checks["originalStateRecovery"] = self.checks["custodyRehearsal"]
        self.assess()
        self.prepare(state="existing")
        for changes in (dict(serial=16), dict(lineage="new"), dict(bindingsSHA256="0"*64)):
            with self.subTest(changes=changes), patch.dict(self.checks["originalStateRecovery"]["restored"], changes):
                self.assess()
        self.checks.pop("originalStateRecovery")
        self.assess()

    def test_authoritative_catalog_approval_and_exact_trial(self):
        for vmid in (None, 9102):
            self.select(vmid)
            self.assess()
        with patch.dict(self.catalog, node_name="other"):
            self.select()
            self.assess()
        self.select()
        for changes in (dict(imageSHA256="0"*64), dict(profileRevision="changed")):
            with patch.dict(self.trial, changes):
                self.assess()
        self.registry["active"].clear()
        self.assertEqual(self.assess()["reason"], "no-active-approval")


if __name__ == "__main__":
    unittest.main()
