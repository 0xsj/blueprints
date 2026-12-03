# Placement builder

A blueprint for placement-scoring builders: put buildings on a small island,
score from what is nearby, earn packs of new buildings, and stop when nothing
more fits. The promised behavior is in
[the contract](../../contracts/behavior/placement-builder.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/placement-builder
make test PROJECT=blueprints/placement-builder
```

Mouse controls on a desktop: left drag pans, right drag turns, the wheel
zooms, a click taps.

## Layout

```text
rules/     the game, with no nodes: map, definitions, scoring, packs
game/      the scene: island drawing, building models, HUD, input
art/       3D models, as glTF files
data/      placement.json, every building, pack and threshold
tests/     headless tests for the rules
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Content:** edit `data/placement.json`. Buildings, bonuses, packs, map size
  and thresholds are all data; a mistake is reported with its location when
  the game starts.
- **Look:** each building's model is `art/models/<shape>.glb`. Replace a
  file to change a building, or add one for a new `shape`. Models stand on the
  ground at the origin and fit in one cell. Terrain colours and heights are at
  the top of `game/island_view.gd`. The lighting preset is set
  on the `Lighting` node; `LightingRig` has four to choose from.
- **Sound:** the sounds are synthesised placeholders from the feel addon.
  Register recorded audio under the same names in `game/main.gd` to replace
  them.
- **Saved data:** when you change what a run stores, raise `SAVE_VERSION` in
  `game/main.gd`, register a migration on `_app.saves` there, and extend
  `to_dictionary` and `restore` in `rules/placement_game.gd` together.
- **Island shape:** `IslandMap.generate` in `rules/island_map.gd`.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the models
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/placement-builder`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game, optionally sends taps, and saves a
screenshot. For a mid-game picture:

```sh
godot --path blueprints/placement-builder -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_autoplay --arg=14
```

The game continues a saved run on start. Add `--no-save` after the bare `--`
to start fresh and leave the save alone; `debug_autoplay` does that itself.
Add `--seed=7` to get the same island every time, so taps land where you
expect.
