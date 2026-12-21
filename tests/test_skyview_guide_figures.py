"""Reader placement regressions independent of rendering and Git history."""

from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
import check_guide_figures as figures


VIEWS = {
    "controlled-proxy-pair": "SoftwareIntakeControlledProxyPair.svg",
    "cache-full-clones": "SoftwareIntakeCacheFullClones.svg",
    "cache-guest-realization": "SoftwareIntakeCacheGuestRealization.svg",
    "cache-host-placement": "SoftwareIntakeCacheHostPlacement.svg",
}
REGISTERED = {
    figures.GENERATED / "software-intake" / svg: (view_id, None, None)
    for view_id, svg in VIEWS.items()
}


def image(view_id):
    uri = "../../../architecture/generated/software-intake/" + VIEWS[view_id]
    return f"[![{view_id}]({uri})]({uri})"


STAGE = f"""# Stage 1
{image("controlled-proxy-pair")}
## Step 3: Choose the template
### Cache full-clone deployment
{image("cache-full-clones")}
## Step 5: Set up networking
### Cache guest realization
{image("cache-guest-realization")}
## Step 8: Provision
### 8a: Configure the pair
#### Enroll the redundant cache in Proxmox HA
{image("cache-host-placement")}
"""


class ReaderPlacement(unittest.TestCase):
    def test_platform_solution_opens_proxmox_guide_before_details(self):
        page = figures.ROOT / figures.PLATFORM
        path = figures.GENERATED / "platform" / "SharedPlatformSolution.svg"
        registered = {path: ("shared-platform-solution", None, None)}
        picture = "![Platform](../../../../architecture/generated/platform/SharedPlatformSolution.svg)"
        opening = f"# Proxmox foundation\n{picture}\n## Step 1\n"
        self.assertEqual(figures.check_reader_placements(page, opening, registered), ({path}, []))
        for misplaced in (f"![Detail](detail.svg)\n{picture}", f"## Step 1\n{picture}"):
            with self.subTest(misplaced=misplaced):
                _, errors = figures.check_reader_placements(page, "# Foundation\n" + misplaced, registered)
                self.assertTrue(any("shared-platform-solution" in error for error in errors))

    def test_new_layout_must_reach_the_manifest(self):
        with tempfile.TemporaryDirectory() as temporary, patch.object(figures, "ROOT", Path(temporary)):
            path = figures.ROOT / "scripts/skyview/Cache.views.json"
            path.parent.mkdir(parents=True)
            path.write_text('{"views":[{"id":"cache-overview"}]}', encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "cache-overview"):
                figures.check_saved_selections([])
            figures.check_saved_selections([{"selection": "scripts/skyview/Cache.views.json",
                                             "id": "cache-overview"}])

    def test_only_visible_reader_embeds_count(self):
        page = figures.ROOT / "docs/reference/guide/README.md"
        embed = image("controlled-proxy-pair")
        for hidden in (
            f"<details>\n\n{embed}\n\n</details>",
            f"<details><details open>{embed}</details></details>",
            f"<!--\n{embed}\n-->",
            f"~~~md\n{embed}\n~~~",
            "    " + embed,
            embed.replace("!", ""),
        ):
            with self.subTest(hidden=hidden):
                text = "# Reader guide\n" + hidden
                self.assertEqual(figures.check_reader_placements(page, text, REGISTERED), (set(), []))
                text += f"\n<details open>\n\n{embed}\n\n</details>"
                displayed, errors = figures.check_reader_placements(page, text, REGISTERED)
                self.assertEqual(errors, [])
                self.assertEqual(len(displayed), 1)

    def test_solution_precedes_details_and_each_detail_follows_its_step(self):
        page = figures.ROOT / figures.INTAKE_STAGE
        self.assertEqual(figures.check_reader_placements(page, STAGE, REGISTERED), (set(REGISTERED), []))
        for before, after, diagnostic in (
            ("# Stage 1", "# Stage 1\n" + image("cache-full-clones"), "first figure"),
            ("Step 3:", "Step 4:", "cache-full-clones"),
            ("Step 5:", "Step 6:", "cache-guest-realization"),
            ("8a:", "8b:", "cache-host-placement"),
            ("## Step 3:", "![old](../../reference/diagrams/legacy-model/SoftwareIntakeSolutionDesign.svg)"
             "\n## Step 3:", "retired G013"),
        ):
            with self.subTest(diagnostic=diagnostic):
                changed = STAGE.replace(before, after)
                _, errors = figures.check_reader_placements(page, changed, REGISTERED)
                self.assertTrue(any(diagnostic in error for error in errors), errors)

    def test_protected_collection_precedes_receiver_producer_and_recovery(self):
        names = {
            "ProtectedLoggingSolution": "protected-logging-solution",
            "ProtectedLoggingReceiverRealization": "protected-logging-receiver",
            "ProtectedLoggingProducer": "protected-logging-producer",
            "ProtectedLoggingCheckpointRecovery": "protected-checkpoint-recovery",
        }
        registered = {
            figures.GENERATED / "trust-and-evidence" / f"{stem}.svg": (key, None, None)
            for stem, key in names.items()
        }
        overview, guest, producer, recovery = [
            f"![{stem}](../../../architecture/generated/trust-and-evidence/{stem}.svg)" for stem in names
        ]
        page = figures.ROOT / figures.LOGGING_STAGE
        text = (f"# Stage 3\n{overview}\n## Step 2: VM\n{guest}\n"
                f"## Step 3: Producers\n{producer}\n## Step 7: Retention\n{recovery}")
        self.assertEqual(figures.check_reader_placements(page, text, registered), (set(registered), []))
        for change, diagnostic in (
            (text.replace(overview, recovery), "first figure"),
            (text.replace("Step 3:", "Step 4:"), "protected-logging-producer"),
            (text.replace("Step 7:", "Step 6:"), "protected-checkpoint-recovery"),
        ):
            _, errors = figures.check_reader_placements(page, change, registered)
            self.assertTrue(any(diagnostic in error for error in errors), errors)

    def test_reader_baseline_keeps_chapter_and_stage_numbers(self):
        self.assertEqual(figures.current_path("docs/03-deployment/stage-01-software-intake/README.md"),
                         figures.INTAKE_STAGE)
        self.assertEqual(figures.current_path("docs/05-operations/02-software-intake/README.md"),
                         figures.INTAKE_OPERATIONS)
