# Readiness

Last updated 2026-11-24.

**Ready** means a generated copy builds and runs on iOS and Android outside
this checkout. Nothing is ready yet.

## Evidence so far

All runs below used Godot 4.5.1 with `ALLOW_ENGINE_MISMATCH=1`, because the
pinned 4.7.2 is not installed on the development machine. Repeat them under
4.7.2 before relying on them.

- `make test`: 27 tests in 3 files passed, loaded through linked addons.
- A deliberately failing test, a test with no checks, and a test with a
  runtime error each made `make test` exit nonzero.
- The catalog's main scene ran headless for ten frames without errors.
- `make engine-check` refused 4.5.1 without the override.
- `make check` reported a removed addon link, and `make link` restored it.

Not yet observed: the catalog in a window, any export, any device or
simulator run, and how linked addons behave in an iOS or Android export.

## Foundation addons

| Addon | Status |
| --- | --- |
| kernel | Implemented, headless tests |
| testing | Implemented, headless tests |
| data, save, modifiers | Planned |
| shell, ui, camera, feel, look | Planned |

## Kits

None. A kit is extracted when a second blueprint needs it.

## Blueprints

| Blueprint | Archetype | Status |
| --- | --- | --- |
| placement-builder | Place buildings on an island for adjacency score | Planned, first |
| crisis-map | Map strategy with spread and dispatch scenarios | Planned |
| board-heroes | Property board game with hero powers | Planned |
| aquarium | Care and management sim | Planned |
| dungeon-run | Party dungeon run with pulls and a timer | Planned |

## Tooling

| Piece | Status |
| --- | --- |
| Registry and addon linking | Implemented for addons and the catalog |
| Generator CLI | Planned |
| iOS and Android export presets | Planned |
| Rust backend | Planned |
