# Architecture

Sections marked **Planned** describe intended structure that is not built.
Everything else is implemented and checked by `make test`.

## Layers

| Layer | Location | May depend on |
| --- | --- | --- |
| Foundation | `foundation/addons/<id>` | `kernel` and other foundation addons |
| Kit (planned) | `kits/addons/<id>` | foundation |
| Blueprint (planned) | `blueprints/<id>` | foundation and kits |
| Catalog | `catalog` | foundation and kits |

Nothing depends on a blueprint or on the catalog. Each addon lists the addons
it needs under `requires` in `blueprints.starters.json`.

A foundation addon is something every blueprint uses. A kit is shared by some.
A kit is created when a second blueprint needs the same thing, by extracting
it from the first; it is not designed ahead of a real use.

## One source, linked

Each addon has a single source directory. A project that uses it has a
relative symbolic link at `<project>/addons/<id>`, so scripts load from
`res://addons/<id>/…` in every project. `scripts/link_addons.py` creates the
links from the registry and reports missing, wrong or unregistered entries.

Generated games will receive real copies of the addons, not links.

## Rules and presentation

Game rules are plain classes that extend `RefCounted`. They hold numbers and
data, take their inputs as arguments, and never touch the scene tree, the
renderer, input, files or the wall clock. Scenes own drawing, input, audio and
frame scheduling, and call the rules.

This keeps rules runnable in headless tests, and reproducible:

- Time comes from `SimClock`, which turns frame time into fixed ticks.
- Randomness comes from `SeededRng`. Rules do not call `randi`, `randf`,
  `randomize` or `RandomNumberGenerator`.
- Expected failures are returned as `Outcome` values with stable codes.
- Inputs from outside (player input, loaded data, saves) are checked at the
  boundary; invalid values are refused or replaced by a documented default.

## Contracts and tests

`contracts/behavior/<id>.md` states what an addon or blueprint promises. Tests
live inside the addon at `tests/test_*.gd`, with their fixtures beside them,
so they travel with the addon and run inside any project that links it.

## Engine

Godot 4.7.2 with the Mobile renderer, GDScript for game code. The version is
pinned in `.godot-version` and the registry.

## Planned

- **Data definitions:** scenarios, species, buildings and similar content as
  validated data files, not code.
- **Modifiers:** one mechanism for powers, upgrades, bonuses and difficulty
  modifiers.
- **Saves:** versioned, with migration.
- **Shell, UI, camera, feel, look:** the remaining foundation addons.
- **Registry entries for blueprints:** each blueprint, its addons and the
  optional modules it accepts; unregistered combinations are refused.
- **Generator:** a TypeScript CLI that copies a registered blueprint and its
  addon closure into an independent project and sets its identity.
- **Backend:** optional Rust services for leaderboards, cloud saves and online
  play.
