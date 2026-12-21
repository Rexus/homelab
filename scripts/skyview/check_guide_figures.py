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
IMAGE = re.compile(r"!\[([^\]\n]+)\]\((?P<url>[^ )\n]+\.svg)\)")
FENCE = re.compile(r"^[ \t]*(?P<fence>" + chr(96) + r"{3,}|~{3,})[ \t]*(?P<language>\w*)")
DATED = re.compile(r"\b(?:november\s+27|27\s+november)\b", re.I)
HEADING = re.compile(r"^(#{1,6})[ \t]+(.+?)\s*#*\s*$")


def markdown_lines(text):
    """Ignore all fenced blocks when locating published SVG captions."""
    fence = None
    for number, line in enumerate(text.splitlines(), 1):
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


def check_saved_selections(views):
    """Detect even a new layout file that the publisher does not yet know about."""
    published = {(view["selection"], view["id"]) for view in views}
    for path in sorted((ROOT / "scripts/skyview").rglob("*.views.json")):
        relative = path.relative_to(ROOT).as_posix()
        for choice in json.loads(path.read_text(encoding="utf-8"))["views"]:
            if (relative, choice["id"]) not in published:
                raise ValueError(f"{relative}: register and publish {choice['id']} before linking its guide")


def registered_views():
    manifest = json.loads((GENERATED / "manifest.json").read_text(encoding="utf-8"))
    check_saved_selections(manifest["views"])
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

FOUNDATION = "docs/deployment/foundation/README.md"
BOOTSTRAP = "docs/deployment/foundation/bootstrap/README.md"
PLATFORM = "docs/deployment/foundation/proxmox/README.md"
TRUST_STAGE = "docs/deployment/stage-02-trust/README.md"
TRUST_SOLUTION = "skyview:trust/CryptographicTrustSolution.svg"
LOGGING_STAGE = "docs/deployment/stage-03-logging/README.md"
OBSERVABILITY_STAGE = "docs/deployment/stage-08-observability/README.md"
FOUNDATION_OVERVIEW = "skyview:foundation/HomelabFoundationReference.svg"
BOOTSTRAP_OVERVIEW = "skyview:foundation/HomelabBootstrapExecutionRealization.svg"

# Reviewed successors retain each original section, visibility and order.
REPLACEMENTS = {
    # D027 remains visible at the provider decision. The CA solution opens Stage 2.
    (TRUST_STAGE, "svg:docs/08-reference/diagrams/stage2-trust.svg"): TRUST_SOLUTION,
    # M014 moves the authenticated log listener from Fabric to VM administration in Control.
    ("docs/reference/capabilities/05-networking/01-firewall-policy.md",
     "mermaid:90f5bf35d900dbc77421302bb9817431bd4fd5197d5aa1b03ea0e0debafbd8ab"):
        "mermaid:9da315c6b6fe2435cc6a0045e41fe116ac2b080700f351c9a909d14586d1fec0",
    # M056–M058 replace their original deployment figures with native views.
    ("docs/deployment/README.md",
     "mermaid:81d386d68650ddf3e4d578c9c10f8f7a0f473be87676670527a992c3187e6fdd"):
        "skyview:deployment/HomelabDeploymentOrder.svg",
    (FOUNDATION, "mermaid:f6cddb22b0b3d73e10ff8a7d0f496ffa96cc7de3b4a501c854d0e2decb0f0232"):
        FOUNDATION_OVERVIEW,
    (BOOTSTRAP, "mermaid:eee30e8d829909ea8e17564f7524af15269620ea36b09fd97c0bde3513758570"):
        BOOTSTRAP_OVERVIEW,
}

# G013 was recovered separately from the reader baseline. Its reviewed successor
# belongs in all three guides, with the details at the point of use.
INTAKE_STAGE = "docs/deployment/stage-01-software-intake/README.md"
INTAKE_OPERATIONS = "docs/operations/02-software-intake/README.md"
INTAKE_REFERENCE = "docs/reference/capabilities/07-software-intake/README.md"
INTAKE_SOLUTION = "skyview:software-intake/SoftwareIntakeControlledProxyPair.svg"
RETIRED_SOLUTION = "svg:docs/reference/diagrams/legacy-model/SoftwareIntakeSolutionDesign.svg"

# Reader tasks below the document title. Match step numbers independently of their wording.
OPENING_VIEWS = {
    FOUNDATION: (FOUNDATION_OVERVIEW, "foundation-bootstrap-reference"),
    BOOTSTRAP: (BOOTSTRAP_OVERVIEW, "foundation-bootstrap-guest-realization"),
    PLATFORM: ("skyview:platform/SharedPlatformSolution.svg", "shared-platform-solution"),
    INTAKE_STAGE: (INTAKE_SOLUTION, "controlled-proxy-pair"),
    TRUST_STAGE: (TRUST_SOLUTION, "cryptographic-trust-solution"),
    LOGGING_STAGE: ("skyview:trust-and-evidence/ProtectedLoggingSolution.svg", "protected-logging-solution"),
    OBSERVABILITY_STAGE: ("skyview:trust-and-evidence/ObservabilitySolution.svg", "observability-solution"),
    INTAKE_OPERATIONS: (INTAKE_SOLUTION, "controlled-proxy-pair"),
}
READER_PLACEMENTS = {
    "docs/deployment/stage-05-identity/README.md": {
        "identity-human-enrollment": ("Step 20:", "20a. Enroll the ordinary user and both keys"),
        "identity-workstation-issuance": ("Step 20:", "20b. Bind the workstation and issue SSH certificates"),
        "identity-administrator-elevation": ("Step 20:", "20c. Authorize administrator actions on the target"),
    },
    "docs/reference/capabilities/09-identity/02-passwordless-access.md": {
        "identity-passwordless-access": (),
    },
    "docs/operations/04-identity.md": {
        "identity-host-administration": ("How does an operator reach a managed host?",),
        "identity-withdrawal": ("How is withdrawal verified within the SLA?",),
        "identity-protected-evidence": ("Where is the protected original for an access decision?",),
        "target-receipts": ("When can a target release a command or confirm closure?",),
    },
    "docs/operations/identity-withdrawal.md": {
        "withdrawal-receipts": ("Confirm withdrawal receipts",),
    },
    FOUNDATION: {
        "foundation-bootstrap-reference": (),
        "foundation-bootstrap-guest-realization": ("Step 3:",),
        "proxmox-host-management-ssh": ("Step 3:", "3f:"),
        "managed-linux-template": ("Step 4:",),
    },
    BOOTSTRAP: {"foundation-bootstrap-guest-realization": ()},
    PLATFORM: {"shared-platform-solution": ()},
    TRUST_STAGE: {
        "cryptographic-trust-solution": (),
        "infrastructure-issuer-realization": ("Step 4:",),
        "offline-ca-ceremony": ("Step 11:",),
        "infrastructure-issuer-obligations": ("Step 14:",),
    },
    "docs/reference/capabilities/08-cryptography/01-certificate-authority.md": {
        "trust-issuer-handoff": ("Issuer readiness and recovery",),
    },
    "docs/operations/03-cryptography/certificate-authority.md": {
        "certificate-lifecycle": ("How is a service certificate renewed?",),
    },
    LOGGING_STAGE: {
        "protected-logging-solution": (),
        "protected-logging-receiver": ("Step 2:",),
        "protected-logging-producer": ("Step 3:",),
        "protected-checkpoint-recovery": ("Step 7:",),
    },
    OBSERVABILITY_STAGE: {
        "observability-solution": ("Expected outcome:",),
        "observability-reader-paths": ("Step 15:",),
    },
    INTAKE_STAGE: {
        "controlled-proxy-pair": (),
        "cache-full-clones": ("Step 3:", "Cache full-clone deployment"),
        "cache-guest-realization": ("Step 5:", "Cache guest realization"),
        "cache-host-placement": ("Step 8:", "8a:", "Enroll the redundant cache in Proxmox HA"),
    },
    INTAKE_OPERATIONS: {
        "controlled-proxy-pair": (),
        "intake-continuity": ("Operating without Tier 2",),
        "cache-service": ("How is a cache recovered?",),
    },
    "docs/operations/06-resilience/protected-logging.md": {
        "protected-logging-sensitive": ("Which security operations need an independent receipt?",),
        "identity-audited-retirement": ("How is an audit-required retirement reconciled?",),
    },
    INTAKE_REFERENCE: {"controlled-proxy-pair": ("Realization",)},
}

RECOVERED_SLOTS = (
    ("docs/reference/capabilities/10-delivery/01-artifact-supply.md",
     "mermaid:1c7bce82264c00fae3509c455c0be69ce8b6113409ac4ad2ca5e76455d64406e"),
    ("docs/reference/capabilities/README.md",
     "mermaid:4de54c192f6ba15fbc5ced4ad65564b2aa13274428d354e0aa6b7faddaacff7e"),
    ("architecture/README.md",
     "mermaid:28637ccae0b76048f3524732ca33decbb3815699969098fe98f84a7b309bf941"),
    ("docs/deployment/stage-02-trust/step-15b-verified-intake.md",
     "mermaid:3f314becb2009debf71840e1861c26cea63041d4eb82c04d5e983b0664fb4909"),
    ("docs/operations/02-software-intake/verified-publication.md",
     "mermaid:1f9bea892870440ecb804c7009d6c36049dfe90953b1eb840409471b7f953fdf"),
    ("docs/reference/capabilities/08-cryptography/04-usb-hsm.md",
     "svg:docs/reference/diagrams/usb-key-service-context.svg"),
    ("docs/deployment/stage-02-trust/procedures/pkcs11-remoting.md",
     "svg:docs/reference/diagrams/pkcs11-provider-placement.svg"),
    ("docs/reference/capabilities/11-operations/04-backup-recovery.md",
     "svg:docs/reference/diagrams/backup-recovery-context.svg"),
    ("docs/deployment/stage-08-observability/README.md",
     "svg:docs/reference/diagrams/signal-pipelines.svg"),
    ("docs/deployment/stage-10-lab-environments/step-5b-telemetry.md",
     "svg:docs/reference/diagrams/workload-telemetry-placement.svg"),
    (INTAKE_STAGE, INTAKE_SOLUTION),
    (INTAKE_OPERATIONS, INTAKE_SOLUTION),
    (INTAKE_REFERENCE, "svg:docs/reference/diagrams/legacy-model/SoftwareIntakeLogicalDesign.svg"),
    (INTAKE_REFERENCE, INTAKE_SOLUTION),
)

FIGURE_MARKUP = re.compile(r"(?i:<(?P<close>/?)details\b(?P<attrs>[^>]*)>)|" + IMAGE.pattern)
OPEN = re.compile(r"(?:^|\s)open(?:\s*=|\s|$)", re.I)
COMMENT = re.compile(r"<!--.*?(?:-->|$)")


def figure_slots(path, text, *, historical=False):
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
        if line.startswith(("    ", "\t")):
            continue
        heading = HEADING.match(line) if not details else None
        if heading:
            level = len(heading[1])
            section = [(depth, title) for depth, title in section if depth < level]
            section.append((level, heading[2]))
        # A disclosure may open and close on the same line as the figure.
        for match in FIGURE_MARKUP.finditer(line):
            url = match["url"]
            if url is None:
                if match["close"]:
                    if details:
                        details.pop()
                else:
                    details.append(bool(OPEN.search(match["attrs"])))
                continue
            if "://" in url:
                continue
            target = (path.parent / unquote(url)).resolve()
            if target.is_relative_to(ROOT / "docs"):
                yield "svg:" + target.relative_to(ROOT).as_posix(), all(details), tuple(section)
            elif target.is_relative_to(GENERATED):
                key = "skyview:" + target.relative_to(GENERATED).as_posix()
                if not historical or key in REPLACEMENTS.values():
                    yield key, all(details), tuple(section)


def current_path(historical):
    """Only the top-level guide directories lost their prefixes after the reader baseline."""
    return re.sub(r"^docs/0[2-8]-", "docs/", historical)


def check_reader_placements(path, text, registered):
    """Count only visible, in-context embeds. A secondary copy may remain collapsible."""
    filename = path.relative_to(ROOT).as_posix()
    required = READER_PLACEMENTS.get(filename, {}).copy()
    slots = list(figure_slots(path, text))
    errors = []
    displayed = set()
    if filename in OPENING_VIEWS:
        expected_key, view_id = OPENING_VIEWS[filename]
        if not slots or slots[0][0] != expected_key or not slots[0][1]:
            errors.append(f"{filename}: show {view_id} as the first figure")
    for key, visible, section in slots:
        if key == RETIRED_SOLUTION:
            errors.append(f"{filename}: replace the retired G013 image with controlled-proxy-pair")
        if not (key.startswith("skyview:") and visible and section):
            continue
        output = GENERATED / key.removeprefix("skyview:")
        if output not in registered:
            continue  # The caption check reports the unknown SVG with its line number.
        displayed.add(output)
        view_id = registered[output][0]
        if view_id in required:
            headings = tuple(title for depth, title in section if depth > 1)
            expected = required[view_id]
            if len(headings) == len(expected) and all(
                title.startswith(prefix) for title, prefix in zip(headings, expected)
            ):
                del required[view_id]
    for view_id, headings in required.items():
        location = " / ".join(headings) or "the document opening"
        errors.append(f"{filename}: show {view_id} in {location}")
    return displayed, errors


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
            filename = current_path(record.filename)
            path = ROOT / filename
            original = archive.read(record).decode("utf-8")
            slots = list(figure_slots(ROOT / record.filename, original, historical=True))
            if not slots:
                continue
            count += len(slots)
            content = path.read_text(encoding="utf-8") if path.is_file() else ""
            retained = list(figure_slots(path, content))
            offset = 0
            for key, visible, section in slots:
                key = REPLACEMENTS.get((filename, key), key)
                if key.startswith("svg:"):
                    image = current_path(key.removeprefix("svg:"))
                    images.add(image)
                    key = "svg:" + image
                found = next((index for index in range(offset, len(retained))
                              if retained[index][0] == key and retained[index][2] == section
                              and (not visible or retained[index][1])), None)
                if found is None:
                    title = section[-1][1] if section else "document opening"
                    errors.append(f"{filename}: missing visible figure in {title!r} ({key})")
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
    for _, line in markdown_lines(guide.read_text(encoding="utf-8")):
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
        text = path.read_text(encoding="utf-8")
        if path.is_relative_to(ROOT / "docs") and not path.is_relative_to(ROOT / "docs/engineering"):
            visible, placement_errors = check_reader_placements(path, text, registered)
            displayed.update(visible)
            errors.extend(placement_errors)
        content = list(markdown_lines(text))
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
                count += 1
    for path in sorted(registered.keys() - displayed):
        errors.append(f"{path.relative_to(ROOT).as_posix()}: visibly embed {registered[path][0]} "
                      "under a reader guide heading")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Checked {count} captions and all {len(registered)} published SkyView views in reader guides.")
    print(f"Checked sections, visibility and order for {original_count} original figure slots.")
    print(f"Checked focused review paths for all {overview_count} System Overall cards.")
    return 0


if __name__ == "__main__":
    raise SystemExit(check())
