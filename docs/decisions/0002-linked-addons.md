# 0002: One addon source, linked into projects

Date: 2026-11-24. Status: accepted.

## Decision

Shared code lives in Godot addon directories under `foundation/addons` and
`kits/addons`. Each registered project gets a relative symbolic link per addon
in its own `addons/` directory, created from `blueprints.starters.json` by
`scripts/link_addons.py`. Generated games get real copies.

## Why

Godot loads code only from inside a project directory. Linking gives every
project the same `res://addons/<id>/…` paths while keeping a single copy to
edit and review.

## Evidence

Observed with Godot 4.5.1 and again with 4.7.2 on macOS, 2026-11-24: the
headless import registered the linked addons' global classes, directory listing followed the links, tests
inside linked addons ran, and Godot wrote its `.uid` files into the real addon
directory.

## Open

Exports follow the links too: a debug Android APK and an iOS Xcode project
exported from the placement builder on 2026-11-24 both packed the linked
addons' scripts.

Not yet checked: behavior in the editor's file panel. If that fails, replace
links with copied directories and a drift check in `make check`.

## Consequences

- Symbolic links are committed to Git; the repository targets macOS and Linux.
- Two projects that link the same addon share its `.uid` files, which is
  intended.
