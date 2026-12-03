# Aquarium

A blueprint for a care-and-management game: keep tanks of sea creatures fed
and clean so that they grow and draw paying visitors, and work through goals
that unlock more. It never ends, and it makes up for the time the player was
away. The promised behavior is in
[the contract](../../contracts/behavior/aquarium.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/aquarium
make test PROJECT=blueprints/aquarium
```

On a desktop, a click taps, left drag pans, right drag turns and the wheel
zooms.

## Layout

```text
rules/     the simulation, with no nodes: content loading and the aquarium
game/      the scene: tanks and swimming creatures, HUD, input, time away
data/      aquarium.json: tanks, species, upgrades, goals, events, numbers
art/       3D models, as glTF files
tests/     headless tests for the rules, the view, the models and time away
addons/    links to the foundation addons the game uses
```

## Making it your own

- **Theme:** edit `data/aquarium.json`. Nothing in the rules is about fish:
  rename the species and tanks to make it a zoo, a farm or a plant nursery.
- **Creatures:** a species is drawn with `art/models/<species id>.glb`, or
  the plain `fish.glb` without one. Surfaces coloured pure magenta in a model
  are repainted with the species' colour from the data. How it moves (speed,
  how high it keeps, whether it stays upright) is its entry in `STYLES` in
  `game/aquarium_view.gd`; a species with no entry swims as `DEFAULT_STYLE`.
- **Tanks:** how a kind of tank is drawn, its size and its furniture, is its
  entry in `LOOKS` in the same file; a kind with no entry gets
  `DEFAULT_LOOK`. Tanks stand two to a row, each row higher than the one in
  front, for as many as `max_tanks` allows.
- **Models:** all of them are built by
  `assets/source/aquarium/build_models.py`; `make models` rebuilds them.
- **Pace:** `TICK_RATE` in `game/main.gd` is how many ticks pass in a second.
  Appetite, `dirt_per_size`, prices and appeal in the data set how often the
  player must act and how fast the aquarium grows. Play a simulated hour
  with `play_suggested()` after changing them and see when each goal falls.
- **Time away:** `catch_up_limit` in the data is how many ticks of absence
  count, and `away_share` how much of their usual takings visitors pay
  meanwhile. `TELL_AFTER_SECONDS` in `game/main.gd` is how long the player must
  be gone before they are told what happened.
- **Goals:** a goal counts one of the kinds the rules know. A new kind is
  added to `GOAL_KINDS` and to `_measure` in `rules/aquarium_game.gd`.
- **Saved data:** when you change what an aquarium stores, raise
  `SAVE_VERSION` in `game/main.gd`, register a migration there, and extend
  `to_dictionary` and the save reading in `rules/aquarium_game.gd` together.
- **Identity:** the identifiers and team in `export_presets.cfg` are
  placeholders. The icon is drawn from the models `tools/icon.gd` arranges;
  `make icon PROJECT=blueprints/aquarium` draws it again.

## Captures

```sh
godot --path blueprints/aquarium -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_keeper --arg=1500
```

`debug_keeper` shows an aquarium that the suggested keeper has run for that
many ticks; `debug_neglected` then leaves it alone until creatures are
hungry; `debug_shop` opens the list of creatures to buy; `debug_fresh` is a
new aquarium as a player first sees it.
