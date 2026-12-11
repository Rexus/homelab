"""Verify the reader-facing SkyView figure set and its executable model references."""

import json
from pathlib import Path
import re
import sys
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[2]
GENERATED = ROOT / "architecture/generated"
IMAGE = re.compile(r"!\[([^\]\n]+)\]\(([^ )\n]+\.svg)\)")
LINK = re.compile(r"\[([^\]\n]+)\]\(([^ )\n]+)\)")
FENCE = re.compile(r"^[ \t]*(?P<fence>" + chr(96) + r"{3,}|~{3,})[ \t]*(?P<language>\w*)")
DATED = re.compile(r"\b(?:november\s+27|27\s+november)\b", re.I)


def markdown_lines(document):
    """Ignore code examples while rejecting Mermaid wherever it is declared."""
    fence = None
    for number, line in enumerate(document.read_text(encoding="utf-8").splitlines(), 1):
        marker = FENCE.match(line)
        if marker:
            style, language = marker.group("fence", "language")
            if fence is None:
                fence = style
                yield number, "", language.casefold() == "mermaid"
            elif style[0] == fence[0] and len(style) >= len(fence) and not language:
                fence = None
                yield number, "", False
        elif fence is None:
            yield number, line, False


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


def check():
    registered = registered_views()
    displayed = set()
    errors = []
    count = 0
    for path in guides():
        content = list(markdown_lines(path))
        prose = [line for _, line, _ in content]
        for index, (number, line, mermaid) in enumerate(content):
            location = f"{path.relative_to(ROOT).as_posix()}:{number}"
            if mermaid:
                errors.append(f"{location}: replace the Mermaid block with a SkyView view or text")
            for image in IMAGE.finditer(line):
                uri = image[2]
                resolved = (path.parent / unquote(uri)).resolve()
                if not resolved.is_relative_to(GENERATED):
                    if resolved.is_relative_to(ROOT / "docs"):
                        errors.append(f"{location}: link this reference SVG instead of embedding it")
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
    return 0


if __name__ == "__main__":
    raise SystemExit(check())
