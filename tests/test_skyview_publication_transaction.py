"""Publication transaction unit tests; native validation and rendering are explicitly mocked."""

import argparse
from collections import defaultdict
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from types import ModuleType
import unittest
from unittest.mock import patch
from zipfile import ZipFile


SCRIPTS = Path(__file__).resolve().parents[1] / 'scripts/skyview'


def load_workflow():
    # Import the real publication transaction without loading any native/evaluator adapter.
    dependency = ModuleType('selected_configurations')
    dependency.MODEL_ROOT = SCRIPTS.parents[1] / 'architecture/model'
    dependency.assess_selected = None
    dependency.native_timeout = lambda default: default
    spec = importlib.util.spec_from_file_location('publication_transaction_under_test', SCRIPTS / 'workflow.py')
    module = importlib.util.module_from_spec(spec)
    with patch.dict(sys.modules, {'selected_configurations': dependency}):
        spec.loader.exec_module(module)
    return module


@unittest.skipUnless(sys.platform == 'linux', 'Publication runs in the supported Linux environment')
class PublicationTransaction(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='homelab-publication-transaction-')
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        subprocess.run(["git", "init", "-q"], cwd=self.root, check=True)
        for relative, content in (
            ("docs/guide.md", "Tracked guide"),
            ("docs/03-deployment/stage-01/guide.md", "Original route"),
            ("tests/fixtures/example.sysml", "Test fixture outside the model scope"),
        ):
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
            subprocess.run(["git", "add", relative], cwd=self.root, check=True)
        subprocess.run(["git", "-c", "user.name=Publication fixture",
                        "-c", "user.email=fixture@example.invalid", "-c", "commit.gpgsign=false",
                        "commit", "-qm", "Publication fixture"], cwd=self.root, check=True)
        (self.root / "docs/guide.md").write_text("Working tree guide")
        (self.root / "docs/03-deployment").rename(self.root / "docs/deployment")
        (self.root / "docs/deployment/stage-01/guide.md").write_text("Moved guide")
        (self.root / "docs/deployment/stage-01/notes.md").write_text("Untracked notes")
        (self.root / "private.local").write_text("Untracked fixture")
        self.workflow = load_workflow()
        for relative in self.workflow.REVIEW_READER_FILES:
            reader_asset = self.root / relative
            reader_asset.parent.mkdir(parents=True, exist_ok=True)
            reader_asset.write_bytes(relative.encode())
        (self.root / "docs/local-notes.md").write_text("Untracked local notes")
        models = self.root / 'architecture/model'
        here = self.root / 'scripts/skyview'
        here.mkdir(parents=True, exist_ok=True)
        for name in ('workflow.py', 'check_configurations.py', 'selected_configurations.py', 'InspectConfiguration.java'):
            shutil.copyfile(SCRIPTS / name, here / name)

        self.render_source = models / 'HomelabLogicalArchitecture.sysml'
        placement_source = models / 'views/HomelabPlacementViews.sysml'
        configuration_source = models / 'cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml'
        view_inputs = {
            view: tuple(self.root / path.relative_to(self.workflow.ROOT) for path in paths)
            for view, paths in self.workflow.VIEW_INPUTS.items()
        }
        layouts = defaultdict(list)
        for view, (_, layout) in view_inputs.items():
            layouts[layout].append(view)
        fixture_sources = {source for source, _ in view_inputs.values()}
        fixture_sources.add(models / 'HomelabProject.sysml')
        for source in fixture_sources:
            source.parent.mkdir(parents=True, exist_ok=True)
            source.write_text('package PublicationUnitFixture;\n')
        self.layout = here / 'Homelab.views.json'
        placement = here / 'HomelabPlacement.views.json'
        configuration = here / 'HomelabConfiguration.views.json'
        self.operations = {
            'sample-issue': {'owner': 'HL-OP-ISSUER', 'kind': 'fixture.issue'},
            'sample-approval': {'owner': 'HL-OP-ACCESS', 'kind': 'fixture.approve'},
        }
        coverage_nodes = [{'element': op['owner']} for op in self.operations.values()]
        coverage_nodes.extend({'element': key, 'parent': op['owner']} for key, op in self.operations.items())
        for path, names in layouts.items():
            path.write_text(json.dumps({'views': [
                {'id': name, 'subject': 'UNIT-FIXTURE', 'edges': [],
                 'nodes': coverage_nodes if name == 'protected-logging-sensitive' else []} for name in names]}))
        lock = here / 'toolchain.lock.json'
        lock.write_text(json.dumps({'deploymentBaseline': {'commit': 'unit-fixture'}}))
        provenance = self.root / 'third-party/sysmod/source.json'
        provenance.parent.mkdir(parents=True)
        license_path = provenance.with_name('LICENSE')
        license_path.write_text('Unit fixture notice\n')
        project = models / 'HomelabProject.sysml'
        provenance.write_text(json.dumps({
            'source': {'localPath': project.relative_to(self.root).as_posix(),
                       'sha256': hashlib.sha256(project.read_bytes()).hexdigest()},
            'license': {'localPath': license_path.relative_to(self.root).as_posix(),
                        'sha256': hashlib.sha256(license_path.read_bytes()).hexdigest()}}))
        work = self.root / '.tmp/skyview'
        for name, _, _ in self.workflow.NATIVE_PROBES.values():
            (self.root / f"tests/fixtures/{name}.sysml").write_text(f"package {name};\n")
        output = self.root / 'architecture/generated'
        work.mkdir(parents=True)
        output.mkdir(parents=True)
        self.bundle = work / 'Homelab.skyview.zip'
        self.bundle.write_bytes(b'prior bundle bytes')
        for name in (*self.workflow.NAMES.values(), 'manifest.json'):
            prior = output / name
            prior.parent.mkdir(parents=True, exist_ok=True)
            prior.write_bytes(('prior ' + name).encode())
        self.published_before = {path: path.read_bytes()
                                 for path in (*output.rglob('*'), self.bundle) if path.is_file()}
        paths = {
            'ROOT': self.root, 'HERE': here, 'MODEL_ROOT': models, 'RENDER_SOURCE': self.render_source,
            'PLACEMENT_SOURCE': placement_source, 'CONFIGURATION_SOURCE': configuration_source,
            'WORK': work, 'OUTPUT': output, 'CONFIG': self.layout, 'PLACEMENT_CONFIG': placement,
            'CONFIGURATION_CONFIG': configuration, 'LOCK': lock,
            'PROVENANCE': provenance, '__file__': str(here / 'workflow.py'),
            'VIEW_INPUTS': view_inputs}
        # Stop patches explicitly; their fixture values must not leak into another test.
        self.path_patch = patch.multiple(self.workflow, **paths)
        self.path_patch.start()
        self.addCleanup(self.path_patch.stop)
        self.args = argparse.Namespace(skyview='mock-renderer', toolchain='mock-standards',
                                       adapter='mock-adapter', check=False)

    def publish(self, mutation=None, assessment='passed'):
        identity = {'version': 'unit', 'revision': 'unit', 'sourceState': 'unit', 'executableSHA256': 'unit'}

        def validate(_binary, _toolchain, _lock, source_bytes):
            return (identity,
                    {'release': {'release': 'unit'}, 'lockSHA256': 'unit', 'adapterSHA256': 'unit'},
                    {'status': 'passed', 'filesChecked': len(source_bytes), 'sourceSHA256': 'unit',
                     'diagnostics': [], 'libraryDiagnostics': []})

        rendered = []
        self.last_rendered = rendered

        def render(command):
            if command[1] == 'version':
                return json.dumps(identity)
            view_id = command[command.index('-view') + 1]
            destination = Path(command[command.index('-out') + 1])
            nodes = ''
            if view_id == 'protected-logging-sensitive':
                nodes = ('<g data-model="HL-OP-ISSUER"/><g data-model="HL-OP-ACCESS"/>'
                         '<g data-model="sample-issue" data-parent="HL-OP-ISSUER"/>'
                         '<g data-model="sample-approval" data-parent="HL-OP-ACCESS"/>')
            destination.write_text(f'<svg data-view-id="{view_id}">{nodes}</svg>')
            rendered.append(view_id)
            if mutation and len(rendered) == 1:
                mutation()
            return ''

        with patch.object(self.workflow, 'validate', side_effect=validate), \
             patch.object(self.workflow, 'assess_selected', return_value={
                 'sensitiveOperations': self.operations,
                 'status': assessment, 'placementConsistency': {'cacheMemberIds': sorted(self.workflow.CACHE_GUESTS)}}), \
             patch.object(self.workflow, 'assess_containment', return_value={'status': 'passed'}), \
             patch.object(self.workflow, 'assess_native_probes',
                          return_value={key: {'status': 'passed'} for key in self.workflow.NATIVE_PROBES}), \
             patch.object(self.workflow, 'invoke', side_effect=render) as invocation, \
             patch('sys.stdout', new=io.StringIO()):
            self.workflow.publish(self.args)
        return invocation

    def assert_prior_publication_unchanged(self):
        self.assertEqual({path: path.read_bytes() for path in self.published_before}, self.published_before)

    def test_complete_native_masks_and_per_suite_failure(self):
        adapter = self.root / "Mock.java"
        adapter.write_bytes(b"fixture")
        args = argparse.Namespace(adapter=adapter, toolchain=self.root)
        suites = self.workflow.NATIVE_PROBES
        outputs = {"value": 0, "filesChecked": len(suites) + 1, "diagnostics": []}

        def run(command, **kwargs):
            files = json.loads(kwargs["input"])["files"]
            self.assertEqual(len(files), outputs["filesChecked"])
            expression = "0"
            for index, (name, count, _) in reversed(list(enumerate(suites.values(), start=1))):
                self.assertIn(f"{name}.sysml", files)
                self.assertLessEqual(count, 31)
                expression = f"(if {name}::Prove() == {(1 << count) - 1} ? {expression} else {index})"
            self.assertIn(expression, files["PublicationProbes.sysml"])
            return subprocess.CompletedProcess(command, 0, json.dumps(outputs), "")

        def evaluate():
            return self.workflow.assess_native_probes(args, {"adapterSHA256": hashlib.sha256(b"fixture").hexdigest()}, {})

        with patch.object(self.workflow.subprocess, "run", side_effect=run):
            self.assertEqual(evaluate()["intakeContinuityAssessment"]["casesChecked"], 16)
            for i, (name, _, _) in enumerate(suites.values()):
                with self.subTest(missing=name), self.assertRaisesRegex(RuntimeError, name):
                    outputs["value"] = i + 1
                    evaluate()
            for invalid in (-1, len(suites) + 1):
                outputs["value"] = invalid
                with self.assertRaisesRegex(RuntimeError, "Invalid native probe result"):
                    evaluate()
            outputs["value"] = 0
            outputs["diagnostics"] = ["fixture failed to resolve"]
            with self.assertRaisesRegex(RuntimeError, "incomplete"):
                evaluate()

    def test_svg_with_matched_ids_and_wrong_parent_fails_containment(self):
        view = {"id": "scoped", "nodes": [{"element": "cluster"},
                                          {"element": "namespace", "parent": "cluster"},
                                          {"element": "pod", "parent": "namespace"}],
                "edges": []}
        svg = (b'<svg data-view-id="scoped"><g data-model="cluster"/>'
               b'<g data-model="namespace" data-parent="cluster"/>'
               b'<g data-model="pod" data-parent="namespace"/></svg>')
        self.workflow.verify_membership(svg, view)
        misplaced = svg.replace(b'data-model="pod" data-parent="namespace"',
                                b'data-model="pod" data-parent="cluster"')
        with self.assertRaisesRegex(RuntimeError, r"data-model containment differs.+scoped"):
            self.workflow.verify_membership(misplaced, view)

    def test_republish_repairs_stale_output_and_leaves_current_files_untouched(self):
        self.publish()
        output = self.workflow.OUTPUT
        stable = output / self.workflow.NAMES['foundation-bootstrap-reference']
        stale = output / self.workflow.NAMES['foundation-bootstrap-guest-realization']
        expected = stale.read_bytes()
        os.utime(stable, (1000000000, 1000000000))
        unchanged = stable.stat().st_mtime_ns
        stale.write_bytes(b'outdated')
        self.publish()
        self.assertEqual(stable.stat().st_mtime_ns, unchanged)
        self.assertEqual(stale.read_bytes(), expected)
        with ZipFile(self.bundle) as bundle:
            for path in (stable, stale):
                self.assertEqual(bundle.read(path.relative_to(self.root).as_posix()), path.read_bytes())

    def test_persistent_source_change_during_render_refuses_all_publication_writes(self):
        changed = b'package ChangedDuringRendering;\n'
        with self.assertRaisesRegex(RuntimeError, 'Native sources changed during rendering'):
            self.publish(lambda: self.render_source.write_bytes(changed))
        self.assertEqual(self.render_source.read_bytes(), changed)
        self.assert_prior_publication_unchanged()

    def test_persistent_layout_change_during_render_refuses_all_publication_writes(self):
        changed = self.layout.read_bytes() + b'\n'
        with self.assertRaisesRegex(RuntimeError, 'Presentation or tooling changed during publication'):
            self.publish(lambda: self.layout.write_bytes(changed))
        self.assertEqual(self.layout.read_bytes(), changed)
        self.assert_prior_publication_unchanged()

    def test_failed_or_unavailable_assessment_refuses_before_rendering(self):
        for status in ('failed', 'unavailable'):
            with self.subTest(status=status):
                with self.assertRaisesRegex(RuntimeError, 'Selected native configuration assessment failed or was unavailable'):
                    self.publish(assessment=status)
                self.assertEqual(self.last_rendered, [])
                self.assert_prior_publication_unchanged()

    def test_incomplete_misowned_or_duplicate_kind_refuses_before_rendering(self):
        approval = self.operations['sample-approval']
        for change in (None, {'owner': 'HL-OP-ISSUER'}, {'kind': 'fixture.issue'}):
            with self.subTest(change=change), patch.dict(self.operations):
                if change is None:
                    del self.operations['sample-approval']
                else:
                    self.operations['sample-approval'] = {**approval, **change}
                with self.assertRaisesRegex(RuntimeError, 'Sensitive operation selection'):
                    self.publish()
                self.assertEqual(self.last_rendered, [])
                self.assert_prior_publication_unchanged()

    def test_unchanged_inputs_publish_matching_manifest_and_captured_bundle(self):
        original = self.render_source.read_bytes()
        invocation = self.publish()
        self.assertEqual(set(self.last_rendered), set(self.workflow.NAMES))
        self.assertEqual(len(self.last_rendered), len(self.workflow.NAMES))
        for call in invocation.call_args_list:
            command = call.args[0]
            if command[1] == 'render':
                self.assertNotIn('-palette', command)
        manifest = json.loads((self.root / 'architecture/generated/manifest.json').read_text())
        relative = self.render_source.relative_to(self.root).as_posix()
        self.assertEqual(manifest['sources'][relative], hashlib.sha256(original).hexdigest())
        self.assertEqual(manifest['configurationAssessment']['status'], 'passed')
        self.assertEqual(manifest['sensitiveOperations'], self.operations)
        self.assertEqual(manifest['containmentAssessment']['status'], 'passed')
        self.assertEqual(manifest['proxmoxHaAssessment']['status'], 'passed')
        self.assertEqual(manifest['controlAuditReceiptAssessment']['status'], 'passed')
        self.assertEqual(manifest['vaultTransitStartupAssessment']['status'], 'passed')
        self.assertEqual(manifest['vmidAllocationFormatAssessment']['status'], 'passed')
        self.assertEqual(manifest['softwareIssuerIdentityAssessment']['status'], 'passed')
        self.assertEqual(manifest['intakeContinuityAssessment']['status'], 'passed')
        self.assertNotIn('scripts/skyview/skyview.palette.json', manifest['presentation'])
        with ZipFile(self.bundle) as bundle:
            self.assertEqual(bundle.read(relative), original)
            sidecar = self.render_source.with_name(".HomelabLogicalArchitecture.views.json")
            self.assertEqual(bundle.read(sidecar.relative_to(self.root).as_posix()), self.layout.read_bytes())
            placement_source = self.workflow.PLACEMENT_SOURCE
            placement_path = placement_source.relative_to(self.root).as_posix()
            placement_sidecar = placement_source.with_name(".HomelabPlacementViews.views.json")
            self.assertEqual(bundle.read(placement_path), placement_source.read_bytes())
            self.assertEqual(bundle.read(placement_sidecar.relative_to(self.root).as_posix()),
                             self.workflow.PLACEMENT_CONFIG.read_bytes())
            self.assertNotIn("architecture/model/HomelabPlacementViews.sysml", bundle.namelist())
            self.assertNotIn("architecture/model/.HomelabPlacementViews.views.json", bundle.namelist())
            self.assertEqual(bundle.read("docs/guide.md"), b"Working tree guide")
            self.assertEqual(bundle.read("docs/deployment/stage-01/guide.md"), b"Moved guide")
            self.assertNotIn("docs/03-deployment/stage-01/guide.md", bundle.namelist())
            self.assertNotIn("docs/deployment/stage-01/notes.md", bundle.namelist())
            self.assertEqual(bundle.read("architecture/generated/manifest.json"),
                             (self.root / "architecture/generated/manifest.json").read_bytes())
            self.assertNotIn("tests/fixtures/example.sysml", bundle.namelist())
            for view in manifest["views"]:
                source = Path(view["renderInput"]["path"])
                sidecar = source.with_name(f".{source.stem}.views.json")
                output = Path("architecture/generated") / view["output"]
                layout = (self.root / view["selection"]).read_bytes()
                self.assertEqual(bundle.read(view["selection"]), layout)
                self.assertEqual(bundle.read(sidecar.as_posix()), layout)
                self.assertEqual(bundle.read(output.as_posix()), (self.root / output).read_bytes())
            self.assertNotIn("private.local", bundle.namelist())
            self.assertNotIn("docs/local-notes.md", bundle.namelist())
            for relative in self.workflow.REVIEW_READER_FILES:
                self.assertEqual(bundle.read(relative), relative.encode())
            self.assertIn("architecture/model/HomelabProject.sysml", bundle.namelist())
            for name in bundle.namelist():
                if name.endswith((".sysml", ".kerml")):
                    self.assertTrue(name.startswith("architecture/model/"), name)
            self.assertNotIn('.skyview.palette.json', bundle.namelist())
            self.assertNotIn('skyview.palette.json', bundle.namelist())


if __name__ == '__main__':
    unittest.main()
