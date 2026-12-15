"""Keep the reader figures visible and verify the published SkyView captions."""

from hashlib import sha256
from io import BytesIO
import json
import os
from pathlib import Path
from xml.etree import ElementTree
import re
import subprocess
import sys
from zipfile import ZipFile
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[2]
GENERATED = ROOT / "architecture/generated"
IMAGE = re.compile(r"!\[([^\]\n]+)\]\(([^ )\n]+\.svg)\)")
FENCE = re.compile(r"^[ \t]*(?P<fence>" + chr(96) + r"{3,}|~{3,})[ \t]*(?P<language>\w*)")
DATED = re.compile(r"\b(?:november\s+27|27\s+november)\b", re.I)
HEADING = re.compile(r"^(#{1,6})[ \t]+(.+?)\s*#*\s*$")


def markdown_lines(document):
    """Ignore all fenced blocks when locating published SVG captions."""
    fence = None
    for number, line in enumerate(document.read_text(encoding="utf-8").splitlines(), 1):
        marker = FENCE.match(line)
        if marker:
            style, language = marker.group("fence", "language")
            if fence is None:
                fence = style
                yield number, ""
            elif style[0] == fence[0] and len(style) >= len(fence) and not language:
                fence = None
                yield number, ""
        elif fence is None:
            yield number, line


def check_cnpg_count_labels(view_id, output, assessment):
    """Keep the deployed-count annotations bound to the selected native collections."""
    sizes = assessment["placementConsistency"]["collectionSizes"]
    svg = ElementTree.parse(output)
    for boundary, collection in (("identity", "identityDatabase"), ("inventory", "inventoryDatabase")):
        expected = sizes[collection]
        labels = svg.findall(f".//*[@data-boundary='{boundary}']/{{*}}text")
        visible = [match[1] for label in labels
                   if (match := re.search(r"\b([0-9]+) PostgreSQL instances$", label.text or ""))]
        if type(expected) is not int or expected < 1 or visible != [str(expected)]:
            raise ValueError(f"{view_id}: {collection} count label {visible} differs from selected native count {expected}")


def registered_views():
    manifest = json.loads((GENERATED / "manifest.json").read_text(encoding="utf-8"))
    selections = {}
    registered = {}
    for view in manifest["views"]:
        selection = ROOT / view["selection"]
        if selection not in selections:
            views = json.loads(selection.read_text(encoding="utf-8"))["views"]
            selections[selection] = {choice["id"]: choice["title"] for choice in views}
        output = GENERATED / view["output"]
        source = ROOT / view["renderInput"]["path"]
        if output in registered or not output.is_file() or source.suffix != ".sysml" or not source.is_file():
            raise ValueError(f"{view['id']} needs a distinct SVG and a native render source")
        if view["id"] == "cnpg-claim-collection-review":
            check_cnpg_count_labels(view["id"], output, manifest["configurationAssessment"])
        registered[output] = (view["id"], source, selections[selection][view["id"]])
    return registered


def guides():
    for path in (ROOT / "README.md", ROOT / "architecture/README.md"):
        yield path
    yield from sorted((ROOT / "docs").rglob("*.md"))


def caption_after(lines, index):
    start = index + 1
    while start < len(lines) and not lines[start].strip():
        start += 1
    stop = start
    while stop < len(lines) and lines[stop].strip():
        stop += 1
    return "\n".join(lines[start:stop])



# Last signed reader baseline before the inline figures were removed.
READER_BASELINE = "4eca4a105297b140ae65e7182c4ee39e6463fbce"

# Only the reviewed M056 slot may use this successor. Keep the original section,
# visibility and ordering checks for both original figures and their successors.
REPLACEMENTS = {
    ("docs/03-deployment/README.md",
     "mermaid:81d386d68650ddf3e4d578c9c10f8f7a0f473be87676670527a992c3187e6fdd"):
        "skyview:deployment/HomelabDeploymentOrder.svg",
}

RECOVERED_SLOTS = (
    ("docs/08-reference/capabilities/10-delivery/01-artifact-supply.md",
     "mermaid:1c7bce82264c00fae3509c455c0be69ce8b6113409ac4ad2ca5e76455d64406e"),
    ("docs/08-reference/capabilities/README.md",
     "mermaid:4de54c192f6ba15fbc5ced4ad65564b2aa13274428d354e0aa6b7faddaacff7e"),
    ("architecture/README.md",
     "mermaid:28637ccae0b76048f3524732ca33decbb3815699969098fe98f84a7b309bf941"),
    ("docs/03-deployment/stage-02-trust/step-15b-verified-intake.md",
     "mermaid:3f314becb2009debf71840e1861c26cea63041d4eb82c04d5e983b0664fb4909"),
    ("docs/05-operations/02-software-intake/verified-publication.md",
     "mermaid:1f9bea892870440ecb804c7009d6c36049dfe90953b1eb840409471b7f953fdf"),
    ("docs/08-reference/capabilities/08-cryptography/04-usb-hsm.md",
     "svg:docs/08-reference/diagrams/usb-key-service-context.svg"),
    ("docs/03-deployment/stage-02-trust/procedures/pkcs11-remoting.md",
     "svg:docs/08-reference/diagrams/pkcs11-provider-placement.svg"),
    ("docs/08-reference/capabilities/11-operations/04-backup-recovery.md",
     "svg:docs/08-reference/diagrams/backup-recovery-context.svg"),
    ("docs/03-deployment/stage-08-observability/README.md",
     "svg:docs/08-reference/diagrams/signal-pipelines.svg"),
    ("docs/03-deployment/stage-10-lab-environments/step-5b-telemetry.md",
     "svg:docs/08-reference/diagrams/workload-telemetry-placement.svg"),
    ("docs/03-deployment/stage-01-software-intake/README.md",
     "svg:docs/08-reference/diagrams/legacy-model/SoftwareIntakeSolutionDesign.svg"),
    ("docs/05-operations/02-software-intake/README.md",
     "svg:docs/08-reference/diagrams/legacy-model/SoftwareIntakeSolutionDesign.svg"),
    ("docs/08-reference/capabilities/07-software-intake/README.md",
     "svg:docs/08-reference/diagrams/legacy-model/SoftwareIntakeLogicalDesign.svg"),
    ("docs/08-reference/capabilities/07-software-intake/README.md",
     "svg:docs/08-reference/diagrams/legacy-model/SoftwareIntakeSolutionDesign.svg"),
)

DETAILS = re.compile(r"<(/?)details\b([^>]*)>", re.I)
OPEN = re.compile(r"(?:^|\s)open(?:\s*=|\s|$)", re.I)
COMMENT = re.compile(r"<!--.*?(?:-->|$)")


def figure_slots(path, text):
    """Read reference figure occurrences, sections and visibility in document order."""
    fence = None
    body = []
    details = []
    section = []
    in_comment = False
    for line in text.splitlines():
        if fence is None:
            if in_comment:
                _, close, line = line.partition("-->")
                if not close:
                    continue
                in_comment = False
            fragments = list(COMMENT.finditer(line))
            if fragments:
                in_comment = not fragments[-1][0].endswith("-->")
                line = COMMENT.sub("", line)
        marker = FENCE.match(line)
        if marker:
            style, language = marker.group("fence", "language")
            if fence is None:
                fence = style
                body = [] if language.casefold() == "mermaid" else None
            elif style[0] == fence[0] and len(style) >= len(fence) and not language:
                fence = None
                if body is not None:
                    source = "\n".join(body).strip("\n")
                    yield "mermaid:" + sha256(source.encode()).hexdigest(), all(details), tuple(section)
            elif body is not None:
                body.append(line)
            continue
        if fence is not None:
            if body is not None:
                body.append(line)
            continue
        for tag in DETAILS.finditer(line):
            if tag[1]:
                if details:
                    details.pop()
            else:
                details.append(bool(OPEN.search(tag[2])))
        heading = HEADING.match(line) if not details else None
        if heading:
            level = len(heading[1])
            section = [(depth, title) for depth, title in section if depth < level]
            section.append((level, heading[2]))
        for match in IMAGE.finditer(line):
            url = match[2]
            if "://" in url:
                continue
            target = (path.parent / unquote(url)).resolve()
            if target.is_relative_to(ROOT / "docs"):
                yield "svg:" + target.relative_to(ROOT).as_posix(), all(details), tuple(section)
            elif target.is_relative_to(GENERATED):
                key = "skyview:" + target.relative_to(GENERATED).as_posix()
                if key in REPLACEMENTS.values():
                    yield key, all(details), tuple(section)


def check_retained_figures():
    snapshot = subprocess.check_output(
        [os.environ.get("HOMELAB_BUNDLE_GIT", "git"), "archive", "--format=zip", READER_BASELINE, "docs"],
        cwd=ROOT, timeout=90,
    )
    errors = []
    count = 0
    images = set()
    with ZipFile(BytesIO(snapshot)) as archive:
        for record in archive.infolist():
            if not record.filename.endswith(".md"):
                continue
            path = ROOT / record.filename
            original = archive.read(record).decode("utf-8")
            slots = list(figure_slots(path, original))
            if not slots:
                continue
            count += len(slots)
            content = path.read_text(encoding="utf-8") if path.is_file() else ""
            retained = list(figure_slots(path, content))
            offset = 0
            for key, visible, section in slots:
                key = REPLACEMENTS.get((record.filename, key), key)
                if key.startswith("svg:"):
                    images.add(key.removeprefix("svg:"))
                found = next((index for index in range(offset, len(retained))
                              if retained[index][0] == key and retained[index][2] == section
                              and (not visible or retained[index][1])), None)
                if found is None:
                    title = section[-1][1] if section else "document opening"
                    errors.append(f"{record.filename}: missing visible figure in {title!r} ({key})")
                else:
                    offset = found + 1
    for filename, key in RECOVERED_SLOTS:
        path = ROOT / filename
        content = path.read_text(encoding="utf-8") if path.is_file() else ""
        if not any(slot == key and visible for slot, visible, _ in figure_slots(path, content)):
            errors.append(f"{filename}: missing recovered visible figure ({key})")
        if key.startswith("svg:"):
            images.add(key.removeprefix("svg:"))
    for path in sorted(images):
        if not (ROOT / path).is_file():
            errors.append(f"{path}: missing retained SVG")
    return errors, count + len(RECOVERED_SLOTS)


def check_overall_navigation(registered):
    guide = ROOT / "docs/engineering/connected-architecture.md"
    layout = json.loads((ROOT / "scripts/skyview/Homelab.views.json").read_text(encoding="utf-8"))
    overview = next(view for view in layout["views"] if view["id"] == "system-overall")
    expected = {node["element"] for node in overview["nodes"]}
    routes = {}
    sections = {}
    section = None
    errors = []
    for _, line in markdown_lines(guide):
        if heading := HEADING.match(line):
            if len(heading[1]) <= 3:
                slug = re.sub(r"[^a-z0-9 -]", "", heading[2].lower())
                section = "-".join(slug.split())
                sections.setdefault(section, set())
        if match := re.match(
            r"^\| `(HL-[A-Z0-9-]+)` \| [^|]+ \| \[[^]]+\]\(#([a-z0-9-]+)\) \| "
            r"\[[^]]+\]\(([^ )]+\.svg)\) \|$", line
        ):
            identity, destination, relative = match.groups()
            if identity in routes:
                errors.append(f"{guide.name}: duplicate route for {identity}")
            routes[identity] = destination, (guide.parent / unquote(relative)).resolve()
        if section:
            for relative in re.findall(r"\[[^]]+\]\(([^ )]+\.svg)\)", line):
                sections[section].add((guide.parent / unquote(relative)).resolve())
    errors.extend(f"{guide.name}: no route for System Overall card {identity}"
                  for identity in sorted(expected - routes.keys()))
    errors.extend(f"{guide.name}: route for {identity} has no selected System Overall card"
                  for identity in sorted(routes.keys() - expected))
    for identity, (destination, figure) in routes.items():
        if destination not in sections:
            errors.append(f"{guide.name}: route for {identity} has no #{destination} section")
        elif figure not in sections[destination]:
            errors.append(f"{guide.name}: route for {identity} has no matching diagram in #{destination}")
        if figure not in registered:
            errors.append(f"{guide.name}: route for {identity} has no registered saved diagram")
    return errors, len(routes)


def check():
    registered = registered_views()
    displayed = set()
    errors, original_count = check_retained_figures()
    navigation_errors, overview_count = check_overall_navigation(registered)
    errors.extend(navigation_errors)
    count = 0
    for path in guides():
        content = list(markdown_lines(path))
        prose = [line for _, line in content]
        for index, (number, line) in enumerate(content):
            location = f"{path.relative_to(ROOT).as_posix()}:{number}"
            for image in IMAGE.finditer(line):
                uri = image[2]
                resolved = (path.parent / unquote(uri)).resolve()
                if not resolved.is_relative_to(GENERATED):
                    continue
                if resolved not in registered:
                    errors.append(f"{location}: SVG is missing from the publication manifest")
                    continue
                view_id, source, title = registered[resolved]
                caption = caption_after(prose, index)
                nav = re.search(r"In SkyView, open \[([^\]]+)\]\(([^ )]+)\)\s+and select \*\*([^*]+)\*\*\.", caption)
                explanation = caption[:nav.start()].strip() if nav else ""
                if not explanation or DATED.search(caption) or DATED.search(image[1]):
                    errors.append(f"{location}: describe {view_id} without a migration date")
                if (not nav or (path.parent / unquote(nav[2])).resolve() != source
                        or nav[1] != source.name or nav[3] != title):
                    errors.append(f"{location}: link {source.name} and select {title!r} in the caption")
                if line[image.start()-1:image.start()] != "[" or not line[image.end():].startswith(f"]({uri})"):
                    errors.append(f"{location}: link the figure to its full-size SVG")
                if path.is_relative_to(ROOT / "docs") and not path.is_relative_to(ROOT / "docs/engineering"):
                    displayed.add(resolved)
                count += 1
    for path in sorted(registered.keys() - displayed):
        errors.append(f"{path.relative_to(ROOT).as_posix()}: embed view {registered[path][0]} in a reader guide")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Checked {count} captions and all {len(registered)} published SkyView views in reader guides.")
    print(f"Checked sections, visibility and order for {original_count} original figure slots.")
    print(f"Checked focused review paths for all {overview_count} System Overall cards.")
    return 0


if __name__ == "__main__":
    raise SystemExit(check())
