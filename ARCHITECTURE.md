# Architecture

Sections marked **Planned** describe intended structure that is not built.
Everything else is implemented and checked by `make test`.

## Layers

| Layer | Location | May depend on |
| --- | --- | --- |
| Foundation | `foundation/addons/<id>` | `kernel` and other foundation addons |
| Kit | `kits/addons/<id>` | foundation |
| Module | `modules/addons/<id>` | foundation |
| Blueprint | `blueprints/<id>` | foundation and kits |
| Catalog | `catalog` | foundation and kits |

Nothing depends on a blueprint or on the catalog. Each addon lists the addons
it needs under `requires` in `blueprints.starters.json`.

A foundation addon is something every blueprint uses. A kit is shared by some.
A module is optional: a generated game has it only when asked for with
`--with`, and nothing may depend on one. It joins a game through `GameApp`'s
plugins, described in [the app contract](contracts/behavior/app.md), so no
game code names it.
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

A game whose pieces are moved by the engine's physics, as block topple's
are, keeps the same split: the physics is part of the scene, it reports
what happened, and the rules decide what that means. Such a game is not
reproducible to the last digit, and its tests wait for the physics with
`SceneHarness.simulate`.

## Contracts and tests

`contracts/behavior/<id>.md` states what an addon or blueprint promises. Tests
live inside the addon at `tests/test_*.gd`, with their fixtures beside them,
so they travel with the addon and run inside any project that links it.

## Engine

Godot 4.7.2 with the Mobile renderer, GDScript for game code. The version is
pinned in `.godot-version` and the registry.

## Local backend

The backend has a first local Rust leaderboard service in `backend/rust`,
independent of the Godot projects. It uses configured, in-memory boards and
has no game client yet; see [its contract](contracts/behavior/backend.md).
Hosting, identity and durable storage remain undecided.

Backend construction now starts with shared foundation slices and then
feature modules using domain, application, ports, adapters and transport.
The workspace separates core shared failures/clocks, shared HTTP response
adapters and the current server. The leaderboard has not yet been extracted
into a module. Follow the separate
[backend conventions](backend/ARCHITECTURE.md).

## Planned

- **Data definitions:** scenarios, species, buildings and similar content as
  validated data files, not code.
- **Saves:** versioned, with migration.
- **UI components:** reusable panels and lists. Each blueprint still builds
  its own HUD from the shared theme.
- **Optional modules:** the registry lists each blueprint and its addons; the
  optional modules a blueprint accepts are not modelled yet.
- **Generator:** a TypeScript CLI that copies a registered blueprint and its
  addon closure into an independent project and sets its identity.
- **Backend integration:** optional game clients and generated services for
  leaderboards and cloud saves. Online play remains deferred.
