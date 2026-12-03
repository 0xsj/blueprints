#!/usr/bin/env python3
"""Link registered addons into each registered Godot project.

Every project in blueprints.starters.json gets `<project>/addons/<id>` as a
relative symlink to the addon's single source directory, including addons
pulled in through `requires`.

    python3 scripts/link_addons.py           create or repair links
    python3 scripts/link_addons.py --check   report problems, change nothing

Exits 1 when a problem is found (or remains). A real file or directory in the
way of a link is never replaced.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGISTRY = ROOT / "blueprints.starters.json"


def load_registry() -> tuple[dict[str, dict], list[dict], list[str]]:
    problems: list[str] = []
    data = json.loads(REGISTRY.read_text(encoding="utf-8"))
    addons: dict[str, dict] = {}
    for addon in data.get("addons", []):
        addon_id = addon["id"]
        if addon_id in addons:
            problems.append(f"addon '{addon_id}' is registered twice")
        addons[addon_id] = addon
        if not (ROOT / addon["path"]).is_dir():
            problems.append(f"addon '{addon_id}': {addon['path']} is not a directory")
    for addon in addons.values():
        for needed in addon.get("requires", []):
            if needed not in addons:
                problems.append(f"addon '{addon['id']}' requires unregistered '{needed}'")
    return addons, data.get("projects", []), problems


def closure(wanted: list[str], addons: dict[str, dict]) -> list[str]:
    seen: list[str] = []
    pending = list(wanted)
    while pending:
        addon_id = pending.pop()
        if addon_id in seen or addon_id not in addons:
            continue
        seen.append(addon_id)
        pending.extend(addons[addon_id].get("requires", []))
    return sorted(seen)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="report only")
    parser.add_argument("--paths", action="store_true", help="print project paths and exit")
    parser.add_argument("--blueprints", action="store_true", help="print blueprint ids and exit")
    args = parser.parse_args()

    addons, projects, problems = load_registry()
    if args.blueprints:
        print(" ".join(p["id"] for p in projects if p.get("kind") == "blueprint"))
        return 0
    if args.paths:
        print(" ".join(project["path"] for project in projects))
        return 0
    changed: list[str] = []

    for project in projects:
        project_dir = ROOT / project["path"]
        if not (project_dir / "project.godot").is_file():
            problems.append(f"project '{project['id']}': no project.godot in {project['path']}")
            continue
        for addon_id in project.get("addons", []):
            if addon_id not in addons:
                problems.append(f"project '{project['id']}' uses unregistered addon '{addon_id}'")
        wanted = closure(project.get("addons", []), addons)
        addons_dir = project_dir / "addons"

        for addon_id in wanted:
            link = addons_dir / addon_id
            target = os.path.relpath(ROOT / addons[addon_id]["path"], addons_dir)
            label = f"{project['path']}/addons/{addon_id}"
            if link.is_symlink():
                if os.readlink(link) == target:
                    continue
                if args.check:
                    problems.append(f"{label} points to {os.readlink(link)}, expected {target}")
                    continue
                link.unlink()
            elif link.exists():
                problems.append(f"{label} is a real file or directory, not a link")
                continue
            elif args.check:
                problems.append(f"{label} is missing (run: make link)")
                continue
            addons_dir.mkdir(exist_ok=True)
            link.symlink_to(target, target_is_directory=True)
            changed.append(f"{label} -> {target}")

        if addons_dir.is_dir():
            for entry in sorted(addons_dir.iterdir()):
                if entry.name.startswith(".") or entry.name in wanted:
                    continue
                problems.append(
                    f"{project['path']}/addons/{entry.name} is not registered for this project"
                )

    for line in changed:
        print(f"linked  {line}")
    for line in problems:
        print(f"problem {line}", file=sys.stderr)
    if not problems and not changed:
        print(f"addon links are in place for {len(projects)} project(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
