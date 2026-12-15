"""Prepare SkyView's adjacent saved views for the live Homelab checkout."""

import argparse
import json
from pathlib import Path
import sys
import tempfile

from workflow import MODEL_ROOT, VIEW_INPUTS, WORK, encoded, normalized, sha


def replace_if_unchanged(path, expected, data):
    """Keep the original while writing and check for a concurrent editor save."""
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temporary = Path(handle.name)
        handle.write(data)
    try:
        if expected is None:
            # Exclusive creation also protects files added since the initial scan.
            path.hardlink_to(temporary)
        elif path.is_symlink() or path.read_bytes() != expected:
            raise ValueError(f"{path} changed during refresh. Review before retrying.")
        else:
            temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def refresh(inputs, root, record, check=False):
    # One layout can supply several views of the same native source.
    by_source, expected_ids = {}, {}
    for view_id, (source, layout) in inputs.items():
        if by_source.setdefault(source, layout) != layout:
            raise ValueError(f"Multiple layouts for {source}")
        expected_ids.setdefault(source, set()).add(view_id)

    original = record.read_bytes() if record.exists() else None
    previous = json.loads(original) if original is not None else {}
    current, changes, problems = {}, [], []
    destinations = set()
    resolved_root = root.resolve()
    for source, layout in sorted(by_source.items()):
        if not source.is_file() or not source.resolve().is_relative_to(resolved_root):
            raise ValueError(f"Missing or out-of-tree source: {source}")
        target = source.with_name(f".{source.stem}.views.json")
        destinations.add(target)
        legacy = source.with_suffix(".views.json")
        name = target.relative_to(root).as_posix()
        if legacy.exists() or legacy.is_symlink():
            problems.append(f"Reconcile existing {legacy} with {layout} before creating {name}")
            continue
        if target.is_symlink() or (target.exists() and not target.is_file()):
            problems.append(f"Expected a regular file at {target}")
            continue
        data = normalized(layout)
        ids = [view["id"] for view in json.loads(data)["views"]]
        if sorted(ids) != sorted(expected_ids[source]):
            raise ValueError(f"Saved view IDs differ from the publication registry for {layout}")
        current[name] = sha(data)
        local = target.read_bytes() if target.exists() else None
        if local == data:
            continue
        if local is not None and sha(local) != previous.get(name):
            problems.append(f"Local edits preserved. Compare {target} with {layout}")
        elif check:
            problems.append(f"Missing or outdated {name} from {layout.name}")
        else:
            changes.append((target, local, data))

    # A new workbench view or a moved source can leave an ignored file outside the registry.
    for target in sorted(set(root.rglob(".*.views.json")) - destinations):
        problems.append(f"Unregistered local layout preserved. Review {target}")
    if problems:
        raise ValueError("\n".join(problems))
    if not check:
        for change in changes:
            replace_if_unchanged(*change)
        if original != encoded(current):
            record.parent.mkdir(parents=True, exist_ok=True)
            replace_if_unchanged(record, original, encoded(current))
    return len(current), len(changes)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Report missing or different views without writing")
    args = parser.parse_args()
    try:
        count, changed = refresh(VIEW_INPUTS, MODEL_ROOT, WORK / "local-views.json", args.check)
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"FAIL: {error}")
    print(f"{len(VIEW_INPUTS)} saved views across {count} local layout files. Updated {changed}.")
